import 'package:flutter/material.dart';
import '../../database/models/order_model.dart';
import '../../transactions/order_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../database/models/transaction_model.dart';
import '../../transactions/transaction_repository.dart';
import '../../database/models/database_helper.dart';
import '../../utils/currency_format.dart';

class HistoryPage extends StatefulWidget {
  @override
  _HistoryPageState createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  final OrderRepository _repository = OrderRepository();
  List<Order> _orders = [];
  List<Order> _filteredOrders = [];
  bool _isLoading = true;
  DateTime _selectedDate = DateTime.now();
  final TextEditingController _searchController = TextEditingController();
  
  // For statistics
  int _totalRevenue = 0;
  Map<String, int> _itemQuantities = {};
  Map<String, int> _itemRevenues = {};

  @override
  void initState() {
    super.initState();
    _loadOrders();
    _searchController.addListener(_filterOrders);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _calculateStatistics() {
    _totalRevenue = 0;
    _itemQuantities.clear();
    _itemRevenues.clear();

    for (var order in _orders) {
      _totalRevenue += order.totalAmount;
      
      for (var item in order.items) {
        _itemQuantities[item.itemName] = (_itemQuantities[item.itemName] ?? 0) + item.quantity;
        _itemRevenues[item.itemName] = (_itemRevenues[item.itemName] ?? 0) + (item.price * item.quantity);
      }
    }
  }

  void _filterOrders() {
    final query = _searchController.text.toLowerCase();
    setState(() {
      if (query.isEmpty) {
        _filteredOrders = _orders;
      } else {
        _filteredOrders = _orders.where((order) {
          return order.customerName.toLowerCase().contains(query) ||
                 order.items.any((item) => item.itemName.toLowerCase().contains(query));
        }).toList();
      }
    });
  }

  Future<void> _selectDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() => _selectedDate = picked);
      _loadOrders();
    }
  }

  Future<void> _updateOrderStatus(Order order, String newStatus) async {
    final success = await _repository.updateOrderStatus(order.id!, newStatus);
    if (success) {
      _loadOrders();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Status pesanan berhasil diperbarui')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memperbarui status pesanan')),
      );
    }
  }

  void _showPaymentDialog(Order order) {
    final sisaTagihan = order.totalAmount - order.paidAmount;
    final controller = TextEditingController(text: sisaTagihan.toString());
    String selectedMethod = 'cash';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('Bayar Tagihan'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Total: ${formatRp(order.totalAmount)}'),
              Text('Telah Dibayar: ${formatRp(order.paidAmount)}'),
              Text('Sisa: ${formatRp(sisaTagihan)}', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
              SizedBox(height: 16),
              TextField(
                controller: controller,
                keyboardType: TextInputType.number,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Jumlah Pembayaran',
                  prefixText: 'Rp ',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              SizedBox(height: 16),
              Text('Metode Pembayaran:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: Text('Cash'),
                      selected: selectedMethod == 'cash',
                      onSelected: (_) => setDialogState(() => selectedMethod = 'cash'),
                      selectedColor: Colors.green.withValues(alpha: 0.2),
                    ),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: Text('QRIS'),
                      selected: selectedMethod == 'qris',
                      onSelected: (_) => setDialogState(() => selectedMethod = 'qris'),
                      selectedColor: Colors.blue.withValues(alpha: 0.2),
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('Batal', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              onPressed: () async {
                final amountStr = controller.text.replaceAll(RegExp(r'[^0-9]'), '');
                final amount = int.tryParse(amountStr) ?? 0;

                if (amount <= 0) {
                  ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('Masukkan jumlah yang valid')));
                  return;
                }
                if (amount > sisaTagihan) {
                  ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('Jumlah bayar melebihi sisa tagihan')));
                  return;
                }

                Navigator.pop(ctx);

                final newPaidAmount = order.paidAmount + amount;
                final isFullyPaid = newPaidAmount >= order.totalAmount;

                final updatedOrder = order.copyWith(
                  isPaid: isFullyPaid,
                  paidAmount: newPaidAmount,
                  paymentMethod: selectedMethod,
                );

                final dbHelper = DatabaseHelper.instance;
                await dbHelper.updateOrder(updatedOrder);

                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Pembayaran sebesar ${formatRp(amount)} berhasil dicatat')),
                  );
                  _loadOrders();
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
              child: Text('Konfirmasi Bayar', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  void _showOrderDetails(Order order) {
    final sisaTagihan = order.totalAmount - order.paidAmount;
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Detail Pesanan'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Nama Pemesan: ${order.customerName}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              SizedBox(height: 8),
              Text('Tanggal: ${_formatDateTime(order.orderDate)}'),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Status: ${order.status}'),
                      SizedBox(height: 4),
                      Text(
                        order.isPaid 
                          ? "LUNAS" 
                          : (order.paidAmount > 0 ? "BELUM LUNAS" : "BELUM BAYAR"),
                        style: TextStyle(
                          color: order.isPaid ? Colors.green : (order.paidAmount > 0 ? Colors.orange : Colors.red),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  Column(
                    children: [
                      if (order.status.toLowerCase() == 'pending')
                        TextButton(
                          onPressed: () {
                            Navigator.of(context).pop();
                            _updateOrderStatus(order, 'Completed');
                          },
                          child: Text('Selesaikan'),
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.green,
                          ),
                        ),
                      if (!order.isPaid)
                        ElevatedButton.icon(
                          onPressed: () {
                            Navigator.of(context).pop();
                            _showPaymentDialog(order);
                          },
                          icon: Icon(Icons.payment, size: 16, color: Colors.white),
                          label: Text('Bayar Cicilan', style: TextStyle(color: Colors.white)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue,
                            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              if (!order.isPaid && order.paidAmount > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Telah Dibayar:', style: TextStyle(color: Colors.grey[700])),
                      Text('${formatRp(order.paidAmount)}', style: TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              if (!order.isPaid)
                Padding(
                  padding: const EdgeInsets.only(top: 4.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Sisa Tagihan:', style: TextStyle(color: Colors.grey[700])),
                      Text('${formatRp(sisaTagihan)}', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
                    ],
                  ),
                ),
              Divider(),
              ...order.items.map((item) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.itemName),
                          Text(
                            '${item.quantity}x @ ${formatRp(item.price)}',
                            style: TextStyle(
                              color: Colors.grey[600],
                              fontSize: 12,
                            ),
                          ),
                          if (item.note?.isNotEmpty == true)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                'Catatan: ${item.note}',
                                style: TextStyle(
                                  color: Colors.grey[600],
                                  fontSize: 12,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Text('${formatRp(item.quantity * item.price)}'),
                  ],
                ),
              )),
              Divider(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Total',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    '${formatRp(order.totalAmount)}',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Future<void> _loadOrders() async {
    setState(() {
      _isLoading = true;
    });
    
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getInt('user_id');
    if (userId == null) {
      Navigator.of(context).pushReplacementNamed('/');
      return;
    }
    
    final orders = await _repository.getAllOrders(userId: userId);
    
    // Get all transactions to identify iron items
    final transactionRepo = TransactionRepository();
    final allTransactions = await transactionRepo.getAllTransactions();
    final ironItemIds = allTransactions
        .where((t) => t.type == TransactionType.iron)
        .map((t) => t.id)
        .toSet();

    // Filter out ironing orders
    final laundryOrders = orders.where((order) =>
      !order.items.any((item) => ironItemIds.contains(item.itemId))
    ).toList();
    // Use all laundry orders (including pending) for history view
    final nonPendingLaundry = laundryOrders; // kept variable name for compatibility
    
    setState(() {
      _orders = nonPendingLaundry.where((order) {
        final od = order.orderDate;
        return od.year == _selectedDate.year &&
               od.month == _selectedDate.month &&
               od.day == _selectedDate.day;
      }).toList();
      _calculateStatistics();
      _filteredOrders = _orders; // Initialize filtered orders
      _filterOrders(); // Apply any existing search filter
      _isLoading = false;
    });
  }

  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.day}/${dateTime.month}/${dateTime.year} ${dateTime.hour}:${dateTime.minute.toString().padLeft(2, '0')}';
  }

  String _fmtRp(int amount) {
    String s = amount.toString();
    String result = '';
    int count = 0;
    for (int i = s.length - 1; i >= 0; i--) {
      result = s[i] + result;
      count++;
      if (count == 3 && i > 0) { result = '.' + result; count = 0; }
    }
    return 'Rp $result';
  }

  void _showStatistics() {
    int totalOrders = _filteredOrders.length;
    int totalRevenue = 0;
    int totalPaid = 0;
    int totalPiutang = 0;
    int countLunas = 0;
    int countCicilan = 0;
    int countBelumBayar = 0;
    int amountLunas = 0;
    int amountCicilan = 0;
    int amountBelumBayar = 0;
    int totalSisaCicilan = 0;
    int countPending = 0;
    int countProses = 0;
    int countCompleted = 0;
    Map<String, int> itemQty = {};
    Map<String, int> itemRev = {};

    for (var order in _filteredOrders) {
      totalRevenue += order.totalAmount;
      totalPaid += order.paidAmount;
      totalPiutang += (order.totalAmount - order.paidAmount);

      if (order.isPaid) {
        countLunas++;
        amountLunas += order.totalAmount;
      } else if (order.paidAmount > 0) {
        countCicilan++;
        amountCicilan += order.totalAmount;
        totalSisaCicilan += (order.totalAmount - order.paidAmount);
      } else {
        countBelumBayar++;
        amountBelumBayar += order.totalAmount;
      }

      final s = order.status.toLowerCase();
      if (s == 'completed' || s == 'selesai') {
        countCompleted++;
      } else if (s == 'proses' || s == 'processing') {
        countProses++;
      } else {
        countPending++;
      }

      for (var item in order.items) {
        itemQty[item.itemName] = (itemQty[item.itemName] ?? 0) + item.quantity;
        itemRev[item.itemName] = (itemRev[item.itemName] ?? 0) + (item.price * item.quantity);
      }
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.92,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (_, scrollController) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(children: [
            // Handle bar
            Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 40, height: 4,
              decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)),
            ),
            // Title
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Row(children: [
                Icon(Icons.menu_book_rounded, color: Colors.indigo, size: 24),
                const SizedBox(width: 10),
                const Text('Laporan Laundry', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                const Spacer(),
                IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
              ]),
            ),
            const Divider(height: 1),
            // Content
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.all(20),
                children: [
                  // â•â•â•â•â•â•â•â•â•â•â•â•â•â•â• LAPORAN KEUANGAN â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
                  _sectionHeader('LAPORAN KEUANGAN'),
                  const SizedBox(height: 12),
                  _bookCard([
                    _bookLine('Total Pendapatan', _fmtRp(totalRevenue), bold: true),
                    const Divider(height: 16),
                    _bookLine('Sudah Diterima', _fmtRp(totalPaid), color: Colors.green),
                    _bookLine('Belum Dibayar', '- ${_fmtRp(amountBelumBayar)}', color: Colors.red),
                    _bookLine('Sisa Cicilan', '- ${_fmtRp(totalSisaCicilan)}', color: Colors.orange),
                    _bookDividerDouble(),
                    _bookLine('Total Uang Masuk', _fmtRp(totalPaid), bold: true, color: Colors.green, size: 16),
                    _bookLine('Total Piutang', _fmtRp(totalPiutang), bold: true, color: Colors.red, size: 16),
                  ]),

                  const SizedBox(height: 20),
                  // â•â•â•â•â•â•â•â•â•â•â•â•â•â•â• RINCIAN PESANAN â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
                  _sectionHeader('RINCIAN PESANAN'),
                  const SizedBox(height: 12),
                  _bookCard([
                    _bookLine('Total Pesanan', '$totalOrders pesanan', bold: true),
                    const Divider(height: 16),
                    _bookLineIcon(Icons.check_circle, 'Lunas', '$countLunas pesanan (${_fmtRp(amountLunas)})', Colors.green),
                    const SizedBox(height: 6),
                    _bookLineIcon(Icons.schedule, 'Cicilan', '$countCicilan pesanan (${_fmtRp(amountCicilan)})', Colors.orange),
                    const SizedBox(height: 6),
                    _bookLineIcon(Icons.cancel, 'Belum Bayar', '$countBelumBayar pesanan (${_fmtRp(amountBelumBayar)})', Colors.red),
                    const Divider(height: 20),
                    _bookLine('Rata-rata/Pesanan', totalOrders > 0 ? _fmtRp((totalRevenue / totalOrders).round()) : 'Rp 0'),
                  ]),

                  const SizedBox(height: 20),
                  // â•â•â•â•â•â•â•â•â•â•â•â•â•â•â• STATUS PENGERJAAN â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
                  _sectionHeader('STATUS PENGERJAAN'),
                  const SizedBox(height: 12),
                  _bookCard([
                    _bookProgressLine('Selesai', countCompleted, totalOrders, Colors.green),
                    const SizedBox(height: 10),
                    _bookProgressLine('Proses', countProses, totalOrders, Colors.blue),
                    const SizedBox(height: 10),
                    _bookProgressLine('Pending', countPending, totalOrders, Colors.orange),
                  ]),

                  const SizedBox(height: 20),
                  // â•â•â•â•â•â•â•â•â•â•â•â•â•â•â• RINCIAN PER ITEM â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
                  _sectionHeader('RINCIAN PER ITEM'),
                  const SizedBox(height: 12),
                  if (itemQty.isEmpty)
                    _bookCard([Center(child: Text('Belum ada data', style: TextStyle(color: Colors.grey[400])))])
                  else
                    _bookCard([
                      // Header row
                      Row(children: [
                        Expanded(flex: 3, child: Text('Nama Item', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.grey[600]))),
                        Expanded(flex: 1, child: Text('Qty', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.grey[600]), textAlign: TextAlign.center)),
                        Expanded(flex: 2, child: Text('Pendapatan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.grey[600]), textAlign: TextAlign.end)),
                      ]),
                      const Divider(height: 12),
                      ...(itemQty.keys.toList()..sort((a, b) => (itemRev[b] ?? 0).compareTo(itemRev[a] ?? 0))).map((name) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(children: [
                            Expanded(flex: 3, child: Text(name, style: const TextStyle(fontSize: 13))),
                            Expanded(flex: 1, child: Text('${itemQty[name]}', style: const TextStyle(fontSize: 13), textAlign: TextAlign.center)),
                            Expanded(flex: 2, child: Text(_fmtRp(itemRev[name] ?? 0), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600), textAlign: TextAlign.end)),
                          ]),
                        );
                      }),
                      _bookDividerDouble(),
                      Row(children: [
                        Expanded(flex: 3, child: Text('TOTAL', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                        Expanded(flex: 1, child: Text('${itemQty.values.fold(0, (a, b) => a + b)}', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13), textAlign: TextAlign.center)),
                        Expanded(flex: 2, child: Text(_fmtRp(totalRevenue), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.green), textAlign: TextAlign.end)),
                      ]),
                    ]),

                  const SizedBox(height: 40),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }

  // --- Bookkeeping helper widgets ---
  Widget _sectionHeader(String title) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.indigo.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.indigo, letterSpacing: 1.2)),
    );
  }

  Widget _bookCard(List<Widget> children) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }

  Widget _bookLine(String label, String value, {bool bold = false, Color? color, double size = 14}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(label, style: TextStyle(fontSize: size, fontWeight: bold ? FontWeight.bold : FontWeight.normal, color: color ?? Colors.black87)),
        Text(value, style: TextStyle(fontSize: size, fontWeight: bold ? FontWeight.bold : FontWeight.w600, color: color ?? Colors.black87)),
      ]),
    );
  }

  Widget _bookLineIcon(IconData icon, String label, String value, Color color) {
    return Row(children: [
      Icon(icon, size: 18, color: color),
      const SizedBox(width: 8),
      Expanded(child: Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: color))),
      Text(value, style: TextStyle(fontSize: 13, color: Colors.grey[700])),
    ]);
  }

  Widget _bookDividerDouble() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(children: [
        Container(height: 1, color: Colors.black54),
        const SizedBox(height: 2),
        Container(height: 1, color: Colors.black54),
      ]),
    );
  }

  Widget _bookProgressLine(String label, int count, int total, Color color) {
    final pct = total > 0 ? (count / total) : 0.0;
    return Row(children: [
      Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 10),
      Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 14))),
      Text('$count', style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 14)),
      const SizedBox(width: 6),
      Text('(${(pct * 100).toStringAsFixed(0)}%)', style: TextStyle(color: Colors.grey[500], fontSize: 12)),
    ]);
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return Colors.orange;
      case 'processing':
        return Colors.blue;
      case 'completed':
        return Colors.green;
      case 'cancelled':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateStr = '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}';
    final isToday = _selectedDate.year == DateTime.now().year &&
        _selectedDate.month == DateTime.now().month &&
        _selectedDate.day == DateTime.now().day;

    return Scaffold(
      appBar: AppBar(
        title: Text('Riwayat Pesanan'),
        actions: [
          TextButton.icon(
            onPressed: _selectDate,
            icon: const Icon(Icons.calendar_today, size: 18),
            label: Text(isToday ? 'Hari Ini' : dateStr),
          ),
          IconButton(
            icon: Icon(Icons.analytics_outlined),
            onPressed: _showStatistics,
          ),
          IconButton(
            icon: Icon(Icons.refresh),
            onPressed: _loadOrders,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8.0),
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Cari berdasarkan nama atau item...',
                    prefixIcon: Icon(Icons.search),
                    border: InputBorder.none,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: _isLoading
                ? Center(child: CircularProgressIndicator())
                : _filteredOrders.isEmpty
              ? Center(
                  child: Text(
                    'Belum ada pesanan',
                    style: TextStyle(fontSize: 16, color: Colors.grey),
                  ),
                )
              : ListView.builder(
                  itemCount: _filteredOrders.length,
                  padding: EdgeInsets.all(16),
                  itemBuilder: (context, index) {
                    final order = _filteredOrders[index];
                    return Card(
                      margin: EdgeInsets.only(bottom: 12),
                      child: InkWell(
                        onTap: () => _showOrderDetails(order),
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          order.customerName,
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          _formatDateTime(order.orderDate),
                                          style: TextStyle(
                                            color: Colors.grey[600],
                                            fontSize: 14,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Column(
                                    children: [
                                      Container(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _getStatusColor(order.status)
                                              .withOpacity(0.1),
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: Text(
                                          order.status,
                                          style: TextStyle(
                                            color: _getStatusColor(order.status),
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      SizedBox(height: 4),
                                      Container(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: order.isPaid 
                                              ? Colors.green.withOpacity(0.1)
                                              : (order.paidAmount > 0 
                                                  ? Colors.orange.withOpacity(0.1) 
                                                  : Colors.red.withOpacity(0.1)),
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: Text(
                                          order.isPaid 
                                            ? 'Lunas' 
                                            : (order.paidAmount > 0 ? 'Kurang ${formatRp(order.totalAmount - order.paidAmount)}' : 'Belum Bayar'),
                                          style: TextStyle(
                                            color: order.isPaid 
                                                ? Colors.green 
                                                : (order.paidAmount > 0 ? Colors.orange[800] : Colors.red),
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              SizedBox(height: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${order.items.length} item:',
                                    style: TextStyle(color: Colors.grey[600]),
                                  ),
                                  ...order.items.take(3).map((item) => Padding(
                                    padding: EdgeInsets.only(left: 8, top: 4),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${item.quantity}x ${item.itemName}',
                                          style: TextStyle(
                                            fontSize: 14,
                                            color: Colors.grey[800],
                                          ),
                                        ),
                                        if (item.note?.isNotEmpty == true)
                                          Text(
                                            'Catatan: ${item.note}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey[600],
                                              fontStyle: FontStyle.italic,
                                            ),
                                          ),
                                      ],
                                    ),
                                  )), // Tampilkan 3 item pertama
                                  if (order.items.length > 3)
                                    Padding(
                                      padding: EdgeInsets.only(left: 8, top: 4),
                                      child: Text(
                                        '... dan ${order.items.length - 3} item lainnya',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey[600],
                                          fontStyle: FontStyle.italic,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Total: ${formatRp(order.totalAmount)}',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                  color: Colors.green,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
          ),
        ],
      ),
    );
  }
}
