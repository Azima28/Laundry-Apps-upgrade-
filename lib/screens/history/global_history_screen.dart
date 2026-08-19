import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../database/models/database_helper.dart';
import '../../database/models/order_model.dart';
import '../../database/models/transaction_model.dart';
import '../../services/printer_service.dart';
import '../../transactions/order_repository.dart';
import '../../transactions/transaction_repository.dart';
import '../../utils/app_colors.dart';
import '../../utils/currency_format.dart';
import '../../utils/responsive.dart';

class GlobalHistoryScreen extends StatefulWidget {
  const GlobalHistoryScreen({super.key});

  @override
  State<GlobalHistoryScreen> createState() => _GlobalHistoryScreenState();
}

class _GlobalHistoryScreenState extends State<GlobalHistoryScreen> {
  final DatabaseHelper _db = DatabaseHelper.instance;
  final OrderRepository _orderRepo = OrderRepository();
  final TransactionRepository _transRepo = TransactionRepository();

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  bool _isLoading = true;
  bool _isPrinting = false;
  List<Order> _allOrders = [];
  List<Order> _filteredOrders = [];
  Order? _selectedOrder;

  // Filters
  String _selectedStatusFilter = 'Semua'; // 'Semua', 'Lunas', 'Cicilan', 'Belum Bayar'
  String _selectedServiceFilter = 'Semua'; // 'Semua', 'Laundry', 'Gosok'
  String _selectedDatePreset = 'Hari Ini'; // 'Hari Ini', '7 Hari', 'Bulan Ini', 'Semua Waktu', 'Kustom'
  DateTime? _customStartDate;
  DateTime? _customEndDate;
  DateTime _currentSelectedDate = DateTime.now();

  // Cache for iron item IDs to classify services accurately
  Set<int> _ironItemIds = {};

  // Store metadata
  String _storeName = 'LAUNDRY POS PRO';
  String _storeAddress = 'Outlet Utama';
  String _storePhone = '';

  @override
  void initState() {
    super.initState();
    _loadStoreMeta();
    _loadData();
    _searchController.addListener(_applyFilters);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _loadStoreMeta() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted) {
        setState(() {
          _storeName = prefs.getString('business_name') ?? 'LAUNDRY POS PRO';
          _storeAddress = prefs.getString('business_address') ?? 'Outlet Utama';
          _storePhone = prefs.getString('business_phone') ?? '';
        });
      }
    } catch (_) {}
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      // 1. Load transactions to identify iron vs laundry items
      final allTrans = await _transRepo.getAllTransactions();
      _ironItemIds = allTrans
          .where((t) => t.type == TransactionType.iron)
          .map((t) => t.id!)
          .toSet();

      // 2. Load all orders from DB
      final orders = await _orderRepo.getAllOrders();

      if (mounted) {
        setState(() {
          _allOrders = orders;
          _isLoading = false;
        });
        _applyFilters();

        // On desktop/tablet, auto-select the first order if none selected
        if (_selectedOrder == null && _filteredOrders.isNotEmpty) {
          setState(() {
            _selectedOrder = _filteredOrders.first;
          });
        } else if (_selectedOrder != null) {
          // Refresh the selected order reference from the latest loaded list
          final found = _allOrders.where((o) => o.id == _selectedOrder!.id);
          if (found.isNotEmpty) {
            setState(() {
              _selectedOrder = found.first;
            });
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal memuat data riwayat: $e'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  void _applyFilters() {
    final query = _searchController.text.trim().toLowerCase();
    final now = DateTime.now();

    List<Order> filtered = _allOrders.where((order) {
      // 1. Search Query Filter (Customer Name, Order ID, Phone, Item Names)
      if (query.isNotEmpty) {
        final matchesId = order.id.toString().contains(query) || '#${order.id}'.contains(query);
        final matchesName = order.customerName.toLowerCase().contains(query);
        final matchesPhone = (order.customerPhone ?? '').toLowerCase().contains(query);
        final matchesItems = order.items.any((it) => it.itemName.toLowerCase().contains(query));
        if (!matchesId && !matchesName && !matchesPhone && !matchesItems) {
          return false;
        }
      }

      // 2. Status Filter
      final bool isLunas = order.isPaid || order.paidAmount >= order.totalAmount;
      final bool isCicilan = !isLunas && order.paidAmount > 0;
      final bool isBelumBayar = order.paidAmount == 0;

      if (_selectedStatusFilter == 'Lunas' && !isLunas) return false;
      if (_selectedStatusFilter == 'Cicilan' && !isCicilan) return false;
      if (_selectedStatusFilter == 'Belum Bayar' && !isBelumBayar) return false;

      // 3. Service Filter (Laundry vs Gosok)
      if (_selectedServiceFilter != 'Semua') {
        final hasGosok = order.items.any((it) => _ironItemIds.contains(it.itemId) || it.itemName.toLowerCase().contains('gosok') || it.itemName.toLowerCase().contains('setrika'));
        if (_selectedServiceFilter == 'Gosok' && !hasGosok) return false;
        if (_selectedServiceFilter == 'Laundry' && hasGosok && order.items.every((it) => _ironItemIds.contains(it.itemId))) {
          return false;
        }
      }

      // 4. Date Filter
      final orderDate = order.orderDate;
      if (_selectedDatePreset == 'Hari Ini') {
        if (orderDate.year != _currentSelectedDate.year ||
            orderDate.month != _currentSelectedDate.month ||
            orderDate.day != _currentSelectedDate.day) {
          return false;
        }
      } else if (_selectedDatePreset == '7 Hari') {
        final sevenDaysAgo = now.subtract(const Duration(days: 7));
        if (orderDate.isBefore(DateTime(sevenDaysAgo.year, sevenDaysAgo.month, sevenDaysAgo.day))) {
          return false;
        }
      } else if (_selectedDatePreset == 'Bulan Ini') {
        if (orderDate.year != now.year || orderDate.month != now.month) {
          return false;
        }
      } else if (_selectedDatePreset == 'Kustom') {
        if (_customStartDate != null) {
          final start = DateTime(_customStartDate!.year, _customStartDate!.month, _customStartDate!.day);
          if (orderDate.isBefore(start)) return false;
        }
        if (_customEndDate != null) {
          final end = DateTime(_customEndDate!.year, _customEndDate!.month, _customEndDate!.day, 23, 59, 59);
          if (orderDate.isAfter(end)) return false;
        }
      }

      return true;
    }).toList();

    // Sort newest first
    filtered.sort((a, b) => b.orderDate.compareTo(a.orderDate));

    setState(() {
      _filteredOrders = filtered;
      // If currently selected order is no longer in filtered list, pick the first one on desktop
      if (_selectedOrder != null && !filtered.any((o) => o.id == _selectedOrder!.id)) {
        _selectedOrder = filtered.isNotEmpty ? filtered.first : null;
      }
    });
  }

  Future<void> _pickSingleDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _currentSelectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.primary,
              onPrimary: Colors.white,
              onSurface: AppColors.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _currentSelectedDate = picked;
        _selectedDatePreset = 'Hari Ini';
      });
      _applyFilters();
    }
  }

  Future<void> _pickCustomDateRange() async {
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: _customStartDate != null && _customEndDate != null
          ? DateTimeRange(start: _customStartDate!, end: _customEndDate!)
          : DateTimeRange(start: DateTime.now().subtract(const Duration(days: 7)), end: DateTime.now()),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.primary,
              onPrimary: Colors.white,
              onSurface: AppColors.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _customStartDate = picked.start;
        _customEndDate = picked.end;
        _selectedDatePreset = 'Kustom';
      });
      _applyFilters();
    }
  }

  // ──────────── ACTIONS ────────────

  Future<void> _showSettleBalanceDialog(Order order) async {
    final sisaTagihan = (order.totalAmount - order.paidAmount).clamp(0, order.totalAmount);
    if (sisaTagihan <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pesanan ini sudah lunas.'),
          backgroundColor: AppColors.success,
        ),
      );
      return;
    }

    final TextEditingController amountController = TextEditingController(text: sisaTagihan.toString());
    String selectedMethod = 'cash';
    int enteredAmount = sisaTagihan;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final int remainingAfterPay = (sisaTagihan - enteredAmount).clamp(0, sisaTagihan);
          final bool isFullSettlement = enteredAmount >= sisaTagihan;

          return AlertDialog(
            backgroundColor: AppColors.surface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.primaryBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.account_balance_wallet_rounded, color: AppColors.primary, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Pelunasan Tagihan',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                      ),
                      Text(
                        'Nota #${order.id} • ${order.customerName}',
                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Financial summary card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceAlt,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          _buildSummaryItem('Total Pesanan', formatRp(order.totalAmount), isBold: false),
                          const SizedBox(height: 6),
                          _buildSummaryItem('Sudah Dibayar', formatRp(order.paidAmount), color: AppColors.successDark, isBold: false),
                          const Divider(height: 16, color: AppColors.border),
                          _buildSummaryItem('Sisa Tagihan (Piutang)', formatRp(sisaTagihan), color: AppColors.danger, isBold: true),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Amount input
                    const Text(
                      'Jumlah Pembayaran',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      autofocus: true,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                      decoration: InputDecoration(
                        prefixIcon: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Text('Rp', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primary)),
                        ),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.border)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.border)),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppColors.primary, width: 2)),
                      ),
                      onChanged: (val) {
                        final parsed = int.tryParse(val.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
                        setDialogState(() {
                          enteredAmount = parsed;
                        });
                      },
                    ),
                    const SizedBox(height: 10),

                    // Quick Chips
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ActionChip(
                          avatar: const Icon(Icons.check_circle_outline, size: 16, color: AppColors.primary),
                          label: Text('Bayar Pas (${formatRp(sisaTagihan)})', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.primary)),
                          backgroundColor: AppColors.primaryBg,
                          side: const BorderSide(color: AppColors.primaryLight),
                          onPressed: () {
                            amountController.text = sisaTagihan.toString();
                            setDialogState(() => enteredAmount = sisaTagihan);
                          },
                        ),
                        if (sisaTagihan > 10000)
                          ActionChip(
                            label: const Text('Rp 10.000', style: TextStyle(fontSize: 12)),
                            onPressed: () {
                              amountController.text = '10000';
                              setDialogState(() => enteredAmount = 10000);
                            },
                          ),
                        if (sisaTagihan > 20000)
                          ActionChip(
                            label: const Text('Rp 20.000', style: TextStyle(fontSize: 12)),
                            onPressed: () {
                              amountController.text = '20000';
                              setDialogState(() => enteredAmount = 20000);
                            },
                          ),
                        if (sisaTagihan > 50000)
                          ActionChip(
                            label: const Text('Rp 50.000', style: TextStyle(fontSize: 12)),
                            onPressed: () {
                              amountController.text = '50000';
                              setDialogState(() => enteredAmount = 50000);
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Payment Method Selection
                    const Text(
                      'Metode Pembayaran',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () => setDialogState(() => selectedMethod = 'cash'),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                              decoration: BoxDecoration(
                                color: selectedMethod == 'cash' ? AppColors.successBg : AppColors.surfaceAlt,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: selectedMethod == 'cash' ? AppColors.success : AppColors.border,
                                  width: selectedMethod == 'cash' ? 2 : 1,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.payments_rounded, size: 18, color: selectedMethod == 'cash' ? AppColors.successDark : AppColors.textSecondary),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Tunai / Cash',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                      color: selectedMethod == 'cash' ? AppColors.successDark : AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: InkWell(
                            onTap: () => setDialogState(() => selectedMethod = 'qris'),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                              decoration: BoxDecoration(
                                color: selectedMethod == 'qris' ? AppColors.primaryBg : AppColors.surfaceAlt,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: selectedMethod == 'qris' ? AppColors.primary : AppColors.border,
                                  width: selectedMethod == 'qris' ? 2 : 1,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.qr_code_2_rounded, size: 18, color: selectedMethod == 'qris' ? AppColors.primary : AppColors.textSecondary),
                                  const SizedBox(width: 8),
                                  Text(
                                    'QRIS / Digital',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                      color: selectedMethod == 'qris' ? AppColors.primary : AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Settlement status banner
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: isFullSettlement ? AppColors.successBg : AppColors.warningBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isFullSettlement ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                            size: 16,
                            color: isFullSettlement ? AppColors.successDark : AppColors.warningDark,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              isFullSettlement
                                  ? 'Status setelah bayar: LUNAS PENUH'
                                  : 'Sisa tagihan tersisa: ${formatRp(remainingAfterPay)}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: isFullSettlement ? AppColors.successDark : AppColors.warningDark,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actionsPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Batal', style: TextStyle(color: AppColors.textSecondary)),
              ),
              ElevatedButton.icon(
                onPressed: () async {
                  if (enteredAmount <= 0) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      const SnackBar(content: Text('Masukkan jumlah pembayaran yang valid')),
                    );
                    return;
                  }

                  final newPaidAmount = (order.paidAmount + enteredAmount).clamp(0, order.totalAmount);
                  final isFullyPaid = newPaidAmount >= order.totalAmount;

                  final updatedOrder = order.copyWith(
                    isPaid: isFullyPaid,
                    paidAmount: newPaidAmount,
                    paymentMethod: selectedMethod,
                    paymentTimestamp: DateTime.now(),
                  );

                  Navigator.pop(ctx);

                  final success = await _orderRepo.updateOrder(updatedOrder);
                  if (success) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Pelunasan ${formatRp(enteredAmount)} berhasil dicatat'),
                          backgroundColor: AppColors.successDark,
                        ),
                      );
                      _loadData();
                    }
                  } else {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Gagal menyimpan pelunasan'),
                          backgroundColor: AppColors.danger,
                        ),
                      );
                    }
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.check_rounded, size: 18),
                label: const Text('Konfirmasi Bayar', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _sendWhatsAppMessage(Order order) async {
    String? phone = order.customerPhone;

    // Fallback: search in customer table by name if not in order
    if (phone == null || phone.isEmpty) {
      try {
        final db = await _db.database;
        final res = await db.query('customers', where: 'name = ?', whereArgs: [order.customerName], orderBy: 'id DESC', limit: 1);
        if (res.isNotEmpty) {
          phone = res.first['phone'] as String?;
        }
      } catch (_) {}
    }

    if (!mounted) return;

    // Prompt if phone is still empty or to confirm sending
    final phoneController = TextEditingController(text: phone ?? '');

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: const [
            Icon(Icons.chat_bubble_outline_rounded, color: AppColors.success, size: 24),
            SizedBox(width: 10),
            Text('Kirim Pesan WhatsApp', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Kirim rincian nota & notifikasi status ke pelanggan:', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            const SizedBox(height: 12),
            TextField(
              controller: phoneController,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: 'Nomor WhatsApp',
                hintText: 'Contoh: 081234567890',
                prefixIcon: const Icon(Icons.phone_rounded, color: AppColors.success),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal', style: TextStyle(color: AppColors.textSecondary))),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.success, foregroundColor: Colors.white),
            child: const Text('Kirim WhatsApp'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final inputPhone = phoneController.text.trim();
      if (inputPhone.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Nomor telepon tidak boleh kosong'), backgroundColor: AppColors.danger),
          );
        }
        return;
      }

      String cleanPhone = inputPhone.replaceAll(RegExp(r'[^0-9]'), '');
      if (cleanPhone.startsWith('0')) {
        cleanPhone = '62${cleanPhone.substring(1)}';
      } else if (!cleanPhone.startsWith('62')) {
        cleanPhone = '62$cleanPhone';
      }

      final dateStr = DateFormat('dd/MM/yyyy HH:mm').format(order.orderDate);
      final int unpaid = (order.totalAmount - order.paidAmount).clamp(0, order.totalAmount);
      final String paymentStatusStr = unpaid == 0
          ? 'LUNAS (${order.paymentMethod.toUpperCase()})'
          : 'SISA TAGIHAN: ${formatRp(unpaid)} (Sudah bayar: ${formatRp(order.paidAmount)})';

      // Build item lines
      final StringBuffer itemsBuf = StringBuffer();
      for (var it in order.items) {
        final qtyStr = it.unit == 'kg' || it.weight > 0
            ? '${it.quantityDecimal.toStringAsFixed(1)} kg'
            : '${it.quantity} ${it.unit}';
        itemsBuf.writeln('• ${it.itemName} ($qtyStr) = ${formatRp(it.price)}');
      }

      final String message = '''
Halo Kak ${order.customerName}, terima kasih telah menggunakan layanan kami di *$_storeName*.

🧾 *RINCIAN NOTA #${order.id}*
📅 Tanggal: $dateStr
📦 Status: *${order.status.toUpperCase()}*

*Daftar Layanan:*
${itemsBuf.toString()}
💰 *Total Biaya:* ${formatRp(order.totalAmount)}
💳 *Status Pembayaran:* $paymentStatusStr

Jika ada pertanyaan silakan balas pesan ini. Terima kasih! 🙏
''';

      final uri = Uri.parse('https://wa.me/$cleanPhone?text=${Uri.encodeComponent(message)}');

      try {
        final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (!launched && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Tidak dapat membuka WhatsApp. Pastikan WhatsApp terpasang.'), backgroundColor: AppColors.danger),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Gagal membuka WhatsApp: $e'), backgroundColor: AppColors.danger),
          );
        }
      }
    }
  }

  Future<void> _printReceipt(Order order) async {
    setState(() => _isPrinting = true);
    try {
      final success = await PrinterService.printOrder(order);
      if (mounted) {
        setState(() => _isPrinting = false);
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Nota berhasil dikirim ke printer thermal'),
              backgroundColor: AppColors.successDark,
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Gagal mencetak. Periksa pengaturan printer Anda.'),
              backgroundColor: AppColors.danger,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isPrinting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error printer: $e'), backgroundColor: AppColors.danger),
        );
      }
    }
  }

  Future<void> _updateOrderStatus(Order order, String newStatus) async {
    final success = await _orderRepo.updateOrderStatus(order.id!, newStatus);
    if (success) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Status pesanan #${order.id} diubah ke $newStatus'),
            backgroundColor: AppColors.successDark,
          ),
        );
        _loadData();
      }
    }
  }

  // ──────────── UI BUILDERS ────────────

  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.primaryBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.receipt_long_rounded, color: AppColors.primary, size: 20),
            ),
            const SizedBox(width: 10),
            const Text(
              'Buku Besar & Riwayat Transaksi',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: AppColors.textSecondary),
            tooltip: 'Segarkan Data',
            onPressed: _loadData,
          ),
          const SizedBox(width: 8),
        ],
        elevation: 0,
        backgroundColor: AppColors.surface,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: AppColors.border, height: 1),
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            )
          : isMobile
              ? _buildMobileLayout()
              : _buildDesktopSplitLayout(),
    );
  }

  /// Desktop Master-Detail Split Layout (Left: 40%, Right: 60%)
  Widget _buildDesktopSplitLayout() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Left Master Panel (40% width)
        Expanded(
          flex: 4,
          child: Container(
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(right: BorderSide(color: AppColors.border, width: 1)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildMasterHeaderMetrics(),
                _buildMasterSearchAndFilters(),
                const Divider(height: 1, color: AppColors.border),
                Expanded(
                  child: _buildMasterOrderList(),
                ),
              ],
            ),
          ),
        ),

        // Right Detail Panel (60% width)
        Expanded(
          flex: 6,
          child: Container(
            color: AppColors.background,
            child: _selectedOrder == null
                ? _buildEmptyDetailPlaceholder()
                : _buildDetailPanel(_selectedOrder!),
          ),
        ),
      ],
    );
  }

  /// Mobile Layout: switches between list and full-screen detail
  Widget _buildMobileLayout() {
    if (_selectedOrder != null) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) {
            setState(() => _selectedOrder = null);
          }
        },
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              color: AppColors.surface,
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
                    onPressed: () => setState(() => _selectedOrder = null),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Detail Nota #${_selectedOrder!.id}',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.border),
            Expanded(child: _buildDetailPanel(_selectedOrder!)),
          ],
        ),
      );
    }

    return Column(
      children: [
        _buildMasterHeaderMetrics(),
        _buildMasterSearchAndFilters(),
        const Divider(height: 1, color: AppColors.border),
        Expanded(
          child: _buildMasterOrderList(),
        ),
      ],
    );
  }

  // ──────────── MASTER PANEL WIDGETS (LEFT 40%) ────────────

  Widget _buildMasterHeaderMetrics() {
    int totalOmset = 0;
    int totalDiterima = 0;
    int totalPiutang = 0;

    for (var o in _filteredOrders) {
      totalOmset += o.totalAmount;
      totalDiterima += o.paidAmount;
      final unpaid = (o.totalAmount - o.paidAmount).clamp(0, o.totalAmount);
      totalPiutang += unpaid;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      color: AppColors.surfaceAlt.withValues(alpha: 0.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Text(
                    'Ringkasan Transaksi',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textSecondary),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.primaryBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${_filteredOrders.length} Pesanan',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.primary),
                    ),
                  ),
                ],
              ),
              InkWell(
                onTap: _selectedDatePreset == 'Kustom' ? _pickCustomDateRange : _pickSingleDate,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Row(
                    children: [
                      const Icon(Icons.calendar_today_rounded, size: 14, color: AppColors.primary),
                      const SizedBox(width: 4),
                      Text(
                        _getDateDisplayText(),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.primary),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _buildMiniMetricCard('Total Omset', formatRp(totalOmset), AppColors.primary, Icons.payments_rounded),
              const SizedBox(width: 8),
              _buildMiniMetricCard('Uang Masuk', formatRp(totalDiterima), AppColors.successDark, Icons.arrow_downward_rounded),
              const SizedBox(width: 8),
              _buildMiniMetricCard('Piutang / DP', formatRp(totalPiutang), AppColors.warningDark, Icons.pending_actions_rounded),
            ],
          ),
        ],
      ),
    );
  }

  String _getDateDisplayText() {
    if (_selectedDatePreset == 'Hari Ini') {
      final now = DateTime.now();
      if (_currentSelectedDate.year == now.year &&
          _currentSelectedDate.month == now.month &&
          _currentSelectedDate.day == now.day) {
        return 'Hari Ini';
      }
      return DateFormat('dd MMM yyyy').format(_currentSelectedDate);
    } else if (_selectedDatePreset == '7 Hari') {
      return '7 Hari Terakhir';
    } else if (_selectedDatePreset == 'Bulan Ini') {
      return DateFormat('MMMM yyyy').format(DateTime.now());
    } else if (_selectedDatePreset == 'Kustom' && _customStartDate != null && _customEndDate != null) {
      return '${DateFormat('dd/MM').format(_customStartDate!)} - ${DateFormat('dd/MM').format(_customEndDate!)}';
    }
    return 'Semua Waktu';
  }

  Widget _buildMiniMetricCard(String title, String value, Color color, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 12, color: color),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontSize: 10, color: AppColors.textMuted, fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMasterSearchAndFilters() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Search Bar
          TextField(
            controller: _searchController,
            focusNode: _searchFocusNode,
            style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
            decoration: InputDecoration(
              hintText: 'Cari nama, no nota, nomor HP...',
              hintStyle: const TextStyle(fontSize: 13, color: AppColors.textMuted),
              prefixIcon: const Icon(Icons.search_rounded, size: 18, color: AppColors.textMuted),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded, size: 16, color: AppColors.textMuted),
                      onPressed: () {
                        _searchController.clear();
                        _applyFilters();
                      },
                    )
                  : null,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              filled: true,
              fillColor: AppColors.surfaceAlt,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Date Presets & Status Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildFilterChip('Hari Ini', _selectedDatePreset == 'Hari Ini', () {
                  setState(() => _selectedDatePreset = 'Hari Ini');
                  _applyFilters();
                }),
                const SizedBox(width: 6),
                _buildFilterChip('7 Hari', _selectedDatePreset == '7 Hari', () {
                  setState(() => _selectedDatePreset = '7 Hari');
                  _applyFilters();
                }),
                const SizedBox(width: 6),
                _buildFilterChip('Bulan Ini', _selectedDatePreset == 'Bulan Ini', () {
                  setState(() => _selectedDatePreset = 'Bulan Ini');
                  _applyFilters();
                }),
                const SizedBox(width: 6),
                _buildFilterChip('Semua Waktu', _selectedDatePreset == 'Semua Waktu', () {
                  setState(() => _selectedDatePreset = 'Semua Waktu');
                  _applyFilters();
                }),
                const SizedBox(width: 6),
                _buildFilterChip('Kustom Range', _selectedDatePreset == 'Kustom', _pickCustomDateRange),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildStatusFilterChip('Semua', _selectedStatusFilter == 'Semua', () {
                  setState(() => _selectedStatusFilter = 'Semua');
                  _applyFilters();
                }),
                const SizedBox(width: 6),
                _buildStatusFilterChip('Lunas', _selectedStatusFilter == 'Lunas', () {
                  setState(() => _selectedStatusFilter = 'Lunas');
                  _applyFilters();
                }, badgeColor: AppColors.successDark),
                const SizedBox(width: 6),
                _buildStatusFilterChip('Cicilan', _selectedStatusFilter == 'Cicilan', () {
                  setState(() => _selectedStatusFilter = 'Cicilan');
                  _applyFilters();
                }, badgeColor: AppColors.warningDark),
                const SizedBox(width: 6),
                _buildStatusFilterChip('Belum Bayar', _selectedStatusFilter == 'Belum Bayar', () {
                  setState(() => _selectedStatusFilter = 'Belum Bayar');
                  _applyFilters();
                }, badgeColor: AppColors.danger),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, bool isSelected, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primaryBg : AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? AppColors.primary : AppColors.border,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            color: isSelected ? AppColors.primary : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildStatusFilterChip(String label, bool isSelected, VoidCallback onTap, {Color? badgeColor}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected
              ? (badgeColor != null ? badgeColor.withValues(alpha: 0.1) : AppColors.primaryBg)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? (badgeColor ?? AppColors.primary) : AppColors.border,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (badgeColor != null) ...[
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: badgeColor, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected ? (badgeColor ?? AppColors.primary) : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMasterOrderList() {
    if (_filteredOrders.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: const BoxDecoration(
                  color: AppColors.surfaceAlt,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.inbox_rounded, size: 36, color: AppColors.textMuted),
              ),
              const SizedBox(height: 14),
              const Text(
                'Tidak ada transaksi ditemukan',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 6),
              const Text(
                'Coba ubah kata kunci pencarian atau filter status transaksi.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: AppColors.textMuted),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () {
                  _searchController.clear();
                  setState(() {
                    _selectedStatusFilter = 'Semua';
                    _selectedServiceFilter = 'Semua';
                    _selectedDatePreset = 'Semua Waktu';
                  });
                  _applyFilters();
                },
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Reset Filter', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      itemCount: _filteredOrders.length,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final order = _filteredOrders[index];
        final isSelected = _selectedOrder?.id == order.id;
        return _buildOrderListCard(order, isSelected);
      },
    );
  }

  Widget _buildOrderListCard(Order order, bool isSelected) {
    final int unpaid = (order.totalAmount - order.paidAmount).clamp(0, order.totalAmount);
    final bool isLunas = order.isPaid || order.paidAmount >= order.totalAmount;
    final bool isCicilan = !isLunas && order.paidAmount > 0;

    Color statusBg = AppColors.dangerBg;
    Color statusFg = AppColors.dangerDark;
    String statusText = 'Belum Bayar';
    IconData statusIcon = Icons.error_outline_rounded;

    if (isLunas) {
      statusBg = AppColors.successBg;
      statusFg = AppColors.successDark;
      statusText = 'Lunas';
      statusIcon = Icons.check_circle_rounded;
    } else if (isCicilan) {
      statusBg = AppColors.warningBg;
      statusFg = AppColors.warningDark;
      statusText = 'Cicilan';
      statusIcon = Icons.timelapse_rounded;
    }

    final dateFormatted = DateFormat('dd MMM, HH:mm').format(order.orderDate);
    final itemCount = order.items.fold<int>(0, (sum, it) => sum + it.quantity);

    return InkWell(
      onTap: () {
        setState(() {
          _selectedOrder = order;
        });
      },
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primaryBg.withValues(alpha: 0.6) : AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? AppColors.primary : AppColors.border,
            width: isSelected ? 2 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ]
              : [],
        ),
        child: IntrinsicHeight(
          child: Row(
            children: [
              // Left selection accent stripe
              Container(
                width: 5,
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.primary : Colors.transparent,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(12),
                    bottomLeft: Radius.circular(12),
                  ),
                ),
              ),

              // Main content
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Top Row: Avatar/ID & Status Badge
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 13,
                                backgroundColor: isSelected ? AppColors.primary : AppColors.surfaceAlt,
                                child: Text(
                                  order.customerName.isNotEmpty ? order.customerName[0].toUpperCase() : '?',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: isSelected ? Colors.white : AppColors.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '#${order.id}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textMuted,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                dateFormatted,
                                style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                              ),
                            ],
                          ),

                          // Status Badge
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: statusBg,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(statusIcon, size: 11, color: statusFg),
                                const SizedBox(width: 4),
                                Text(
                                  statusText,
                                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: statusFg),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      // Middle: Customer Name & Items preview
                      Text(
                        order.customerName,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '$itemCount item • ${order.items.map((e) => e.itemName).take(2).join(', ')}${order.items.length > 2 ? '...' : ''}',
                        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 8),

                      // Bottom: Total & Remaining Balance
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            formatRp(order.totalAmount),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          if (unpaid > 0)
                            Text(
                              'Sisa: ${formatRp(unpaid)}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: AppColors.danger,
                              ),
                            )
                          else
                            Text(
                              order.paymentMethod.toUpperCase(),
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textMuted,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ──────────── DETAIL PANEL WIDGETS (RIGHT 60%) ────────────

  Widget _buildEmptyDetailPlaceholder() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.surface,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.border),
            ),
            child: const Icon(
              Icons.receipt_long_rounded,
              size: 48,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Pilih Pesanan untuk Melihat Detail',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
          ),
          const SizedBox(height: 6),
          const Text(
            'Klik salah satu transaksi di daftar sebelah kiri\nuntuk melihat nota digital, rincian pembayaran, dan aksi.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailPanel(Order order) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Detail Action Bar Header
          _buildDetailTopActionBar(order),
          const SizedBox(height: 16),

          // Responsive grid/row of Receipt and Status Summary
          LayoutBuilder(
            builder: (context, constraints) {
              final isWideDetail = constraints.maxWidth >= 700;

              if (isWideDetail) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Left column: Live Receipt Preview (Card 1)
                    Expanded(
                      flex: 6,
                      child: _buildLiveThermalReceiptCard(order),
                    ),
                    const SizedBox(width: 16),
                    // Right column: Payment Breakdown & Quick Actions (Card 2)
                    Expanded(
                      flex: 4,
                      child: Column(
                        children: [
                          _buildPaymentStatusOverviewCard(order),
                          const SizedBox(height: 16),
                          _buildQuickActionCards(order),
                        ],
                      ),
                    ),
                  ],
                );
              }

              // Stacked vertically on narrower detail panel
              return Column(
                children: [
                  _buildPaymentStatusOverviewCard(order),
                  const SizedBox(height: 16),
                  _buildQuickActionCards(order),
                  const SizedBox(height: 16),
                  _buildLiveThermalReceiptCard(order),
                ],
              );
            },
          ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _buildDetailTopActionBar(Order order) {
    final int unpaid = (order.totalAmount - order.paidAmount).clamp(0, order.totalAmount);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Left: Order # and Status badge
          Expanded(
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.primaryBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'NOTA #${order.id}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                _buildOrderStatusDropdown(order),
              ],
            ),
          ),

          // Right: Action buttons
          Wrap(
            spacing: 8,
            children: [
              // Settle Balance Action Button
              if (unpaid > 0)
                ElevatedButton.icon(
                  onPressed: () => _showSettleBalanceDialog(order),
                  icon: const Icon(Icons.account_balance_wallet_rounded, size: 16),
                  label: Text('Pelunasan (${formatRp(unpaid)})'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),

              // WhatsApp Action Button
              ElevatedButton.icon(
                onPressed: () => _sendWhatsAppMessage(order),
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                label: const Text('Kirim WA'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.success,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),

              // Print Receipt Action Button
              OutlinedButton.icon(
                onPressed: _isPrinting ? null : () => _printReceipt(order),
                icon: _isPrinting
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.print_rounded, size: 16),
                label: const Text('Cetak Nota'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.textPrimary,
                  side: const BorderSide(color: AppColors.border),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOrderStatusDropdown(Order order) {
    return PopupMenuButton<String>(
      onSelected: (newStatus) => _updateOrderStatus(order, newStatus),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      itemBuilder: (context) => [
        _buildPopupItem('Pending', 'Pending', Icons.hourglass_empty_rounded, Colors.orange),
        _buildPopupItem('Processing', 'Diproses', Icons.autorenew_rounded, AppColors.primary),
        _buildPopupItem('Ready', 'Siap Diambil', Icons.check_circle_outline_rounded, Colors.teal),
        _buildPopupItem('Completed', 'Selesai', Icons.verified_rounded, AppColors.successDark),
        _buildPopupItem('Cancelled', 'Dibatalkan', Icons.cancel_outlined, AppColors.danger),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: _getOrderStatusColor(order.status).withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _getOrderStatusColor(order.status).withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: _getOrderStatusColor(order.status),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              order.status.toUpperCase(),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: _getOrderStatusColor(order.status),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.arrow_drop_down_rounded, size: 16, color: _getOrderStatusColor(order.status)),
          ],
        ),
      ),
    );
  }

  PopupMenuItem<String> _buildPopupItem(String value, String label, IconData icon, Color color) {
    return PopupMenuItem(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 10),
          Text(label, style: TextStyle(fontSize: 13, color: color, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Color _getOrderStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'completed':
        return AppColors.successDark;
      case 'ready':
        return Colors.teal;
      case 'processing':
        return AppColors.primary;
      case 'pending':
        return Colors.orange;
      case 'cancelled':
        return AppColors.danger;
      default:
        return AppColors.textSecondary;
    }
  }

  /// Live POS Thermal Paper Receipt Widget
  Widget _buildLiveThermalReceiptCard(Order order) {
    final orderDateStr = DateFormat('dd/MM/yyyy HH:mm').format(order.orderDate);
    final int unpaid = (order.totalAmount - order.paidAmount).clamp(0, order.totalAmount);
    final bool isLunas = order.isPaid || order.paidAmount >= order.totalAmount;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Receipt Card Header Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: const BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(16),
              ),
              border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: const [
                    Icon(Icons.receipt_rounded, size: 16, color: AppColors.textSecondary),
                    SizedBox(width: 6),
                    Text(
                      'Live Receipt Preview (Thermal 58mm)',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.textSecondary),
                    ),
                  ],
                ),
                const Text(
                  'Siap Cetak',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.successDark),
                ),
              ],
            ),
          ),

          // Actual Thermal Receipt Content
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Store Name & Info
                Text(
                  _storeName.toUpperCase(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _storeAddress,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                ),
                if (_storePhone.isNotEmpty)
                  Text(
                    'Telp/WA: $_storePhone',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                  ),
                const SizedBox(height: 12),

                // Dashed separator
                _buildDashedLine(),
                const SizedBox(height: 12),

                // Order Meta Details
                _buildReceiptMetaRow('No. Nota', '#${order.id}'),
                _buildReceiptMetaRow('Tanggal', orderDateStr),
                _buildReceiptMetaRow('Pelanggan', order.customerName),
                if (order.customerPhone != null && order.customerPhone!.isNotEmpty)
                  _buildReceiptMetaRow('No. HP', order.customerPhone!),
                _buildReceiptMetaRow('Status Pesanan', order.status.toUpperCase()),

                const SizedBox(height: 12),
                _buildDashedLine(),
                const SizedBox(height: 12),

                // Line Items Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: const [
                    Expanded(
                      flex: 5,
                      child: Text('ITEM / LAYANAN', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text('QTY', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text('SUBTOTAL', textAlign: TextAlign.right, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Item Rows
                ...order.items.map((item) {
                  final qtyStr = item.unit == 'kg' || item.weight > 0
                      ? '${item.quantityDecimal.toStringAsFixed(1)} kg'
                      : '${item.quantity} ${item.unit}';

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 5,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.itemName,
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                                  ),
                                  if (item.unitPrice > 0)
                                    Text(
                                      '@ ${formatRp(item.unitPrice)}',
                                      style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
                                    ),
                                ],
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Text(
                                qtyStr,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                              ),
                            ),
                            Expanded(
                              flex: 3,
                              child: Text(
                                formatRp(item.price),
                                textAlign: TextAlign.right,
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                              ),
                            ),
                          ],
                        ),
                        if (item.note != null && item.note!.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              '* ${item.note}',
                              style: const TextStyle(fontSize: 10, fontStyle: FontStyle.italic, color: AppColors.textMuted),
                            ),
                          ),
                      ],
                    ),
                  );
                }),

                const SizedBox(height: 12),
                _buildDashedLine(),
                const SizedBox(height: 12),

                // Summary Totals
                _buildReceiptTotalRow('TOTAL TAGIHAN', formatRp(order.totalAmount), isPrimary: true),
                const SizedBox(height: 6),
                _buildReceiptTotalRow('TELAH DIBAYAR', formatRp(order.paidAmount), color: AppColors.successDark),
                if (unpaid > 0) ...[
                  const SizedBox(height: 6),
                  _buildReceiptTotalRow('SISA TAGIHAN (HUTANG)', formatRp(unpaid), color: AppColors.danger),
                ],

                const SizedBox(height: 14),

                // Watermark / Stamp Banner
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: isLunas ? AppColors.successBg : (order.paidAmount > 0 ? AppColors.warningBg : AppColors.dangerBg),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isLunas ? AppColors.success : (order.paidAmount > 0 ? AppColors.warning : AppColors.danger),
                      width: 1.5,
                    ),
                  ),
                  child: Text(
                    isLunas ? '*** LUNAS ***' : (order.paidAmount > 0 ? '*** DP / BELUM LUNAS ***' : '*** BELUM DIBAYAR ***'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                      color: isLunas ? AppColors.successDark : (order.paidAmount > 0 ? AppColors.warningDark : AppColors.dangerDark),
                    ),
                  ),
                ),

                const SizedBox(height: 16),
                const Text(
                  'Terima kasih telah mempercayakan pakaian Anda kepada kami!\nHarap simpan nota ini sebagai bukti pengambilan.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentStatusOverviewCard(Order order) {
    final int unpaid = (order.totalAmount - order.paidAmount).clamp(0, order.totalAmount);
    final bool isLunas = order.isPaid || order.paidAmount >= order.totalAmount;
    final double paidPercentage = order.totalAmount > 0 ? (order.paidAmount / order.totalAmount).clamp(0.0, 1.0) : 1.0;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isLunas ? AppColors.successBg : AppColors.warningBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isLunas ? Icons.verified_rounded : Icons.pending_actions_rounded,
                  color: isLunas ? AppColors.successDark : AppColors.warningDark,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Status Finansial', style: TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.bold)),
                    Text(
                      isLunas ? 'LUNAS' : (order.paidAmount > 0 ? 'DIBAYAR SEBAGIAN (DP)' : 'BELUM BAYAR'),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isLunas ? AppColors.successDark : (order.paidAmount > 0 ? AppColors.warningDark : AppColors.danger),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  order.paymentMethod.toUpperCase(),
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Progress Bar
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: paidPercentage,
              minHeight: 8,
              backgroundColor: AppColors.surfaceAlt,
              valueColor: AlwaysStoppedAnimation<Color>(
                isLunas ? AppColors.success : (order.paidAmount > 0 ? AppColors.warning : AppColors.danger),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('${(paidPercentage * 100).toInt()}% Terbayar', style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
              Text(
                'Sisa: ${formatRp(unpaid)}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: unpaid > 0 ? AppColors.danger : AppColors.successDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: 14),

          _buildFinancialRow('Total Nilai Pesanan', formatRp(order.totalAmount), AppColors.textPrimary, isBold: true),
          const SizedBox(height: 8),
          _buildFinancialRow('Jumlah Sudah Dibayar', formatRp(order.paidAmount), AppColors.successDark),
          const SizedBox(height: 8),
          _buildFinancialRow('Sisa Tagihan (Piutang)', formatRp(unpaid), unpaid > 0 ? AppColors.danger : AppColors.textSecondary, isBold: unpaid > 0),
        ],
      ),
    );
  }

  Widget _buildQuickActionCards(Order order) {
    final int unpaid = (order.totalAmount - order.paidAmount).clamp(0, order.totalAmount);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Aksi Cepat Transaksi',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
          ),
          const SizedBox(height: 12),

          // Settle Button
          if (unpaid > 0)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _showSettleBalanceDialog(order),
                icon: const Icon(Icons.account_balance_wallet_rounded, size: 18),
                label: Text('Catat Pelunasan (${formatRp(unpaid)})', style: const TextStyle(fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
              decoration: BoxDecoration(
                color: AppColors.successBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Icon(Icons.check_circle_rounded, color: AppColors.successDark, size: 18),
                  SizedBox(width: 8),
                  Text(
                    'Pesanan Sudah Lunas',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.successDark),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),

          // WhatsApp Button
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _sendWhatsAppMessage(order),
              icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18, color: AppColors.successDark),
              label: const Text('Kirim Notifikasi / Nota via WhatsApp', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.successDark)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.success),
                backgroundColor: AppColors.successBg.withValues(alpha: 0.5),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Print Button
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _isPrinting ? null : () => _printReceipt(order),
              icon: const Icon(Icons.print_rounded, size: 18, color: AppColors.textPrimary),
              label: const Text('Cetak Ulang Nota Thermal', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.border),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ──────────── HELPER WIDGETS ────────────

  Widget _buildSummaryItem(String label, String value, {Color? color, bool isBold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: 13, color: AppColors.textSecondary, fontWeight: isBold ? FontWeight.bold : FontWeight.normal)),
        Text(value, style: TextStyle(fontSize: 13, color: color ?? AppColors.textPrimary, fontWeight: isBold ? FontWeight.bold : FontWeight.w600)),
      ],
    );
  }

  Widget _buildFinancialRow(String label, String value, Color valueColor, {bool isBold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: 13, color: AppColors.textSecondary, fontWeight: isBold ? FontWeight.bold : FontWeight.normal)),
        Text(value, style: TextStyle(fontSize: 14, fontWeight: isBold ? FontWeight.bold : FontWeight.w600, color: valueColor)),
      ],
    );
  }

  Widget _buildReceiptMetaRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
          Text(value, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
        ],
      ),
    );
  }

  Widget _buildReceiptTotalRow(String label, String value, {bool isPrimary = false, Color? color}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: isPrimary ? 13 : 11,
            fontWeight: FontWeight.bold,
            color: color ?? AppColors.textPrimary,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: isPrimary ? 14 : 12,
            fontWeight: FontWeight.bold,
            color: color ?? AppColors.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _buildDashedLine() {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final boxWidth = constraints.constrainWidth();
        const dashWidth = 4.0;
        const dashHeight = 1.0;
        final dashCount = (boxWidth / (2 * dashWidth)).floor();
        return Flex(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          direction: Axis.horizontal,
          children: List.generate(dashCount, (_) {
            return const SizedBox(
              width: dashWidth,
              height: dashHeight,
              child: DecoratedBox(
                decoration: BoxDecoration(color: AppColors.borderDark),
              ),
            );
          }),
        );
      },
    );
  }
}
