import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../database/models/database_helper.dart';
import '../../database/models/customer_model.dart';
import '../../database/models/order_model.dart';
import '../../transactions/order_repository.dart';
import '../../utils/app_colors.dart';
import '../../utils/currency_format.dart';

class CustomerScreen extends StatefulWidget {
  const CustomerScreen({super.key});

  @override
  State<CustomerScreen> createState() => _CustomerScreenState();
}

class _CustomerScreenState extends State<CustomerScreen> {
  final DatabaseHelper _db = DatabaseHelper.instance;
  final OrderRepository _orderRepo = OrderRepository();

  List<Customer> _customers = [];
  List<Customer> _filteredCustomers = [];
  Customer? _selectedCustomer;
  List<Order> _selectedCustomerOrders = [];
  bool _isLoading = true;
  bool _isLoadingOrders = false;

  final TextEditingController _searchController = TextEditingController();
  String _selectedFilter = 'Semua'; // 'Semua', 'Ada Hutang', 'VIP'

  @override
  void initState() {
    super.initState();
    _loadCustomers();
    _searchController.addListener(_filterCustomers);
  }

  @override
  void dispose() {
    _searchController.removeListener(_filterCustomers);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCustomers() async {
    setState(() => _isLoading = true);
    try {
      final data = await _db.getAllCustomers();
      final list = data.map((e) => Customer.fromMap(e)).toList();
      if (mounted) {
        setState(() {
          _customers = list;
          _filterCustomers();
          if (_customers.isNotEmpty && _selectedCustomer == null) {
            _selectCustomer(_customers.first);
          } else if (_selectedCustomer != null) {
            final stillExists = _customers.firstWhere(
              (c) => c.id == _selectedCustomer!.id,
              orElse: () => _customers.first,
            );
            _selectCustomer(stillExists);
          }
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _filterCustomers() {
    final query = _searchController.text.trim().toLowerCase();
    setState(() {
      _filteredCustomers = _customers.where((c) {
        final matches = c.name.toLowerCase().contains(query) || c.phone.contains(query);
        return matches;
      }).toList();
    });
  }

  Future<void> _selectCustomer(Customer customer) async {
    setState(() {
      _selectedCustomer = customer;
      _isLoadingOrders = true;
    });

    try {
      final allOrders = await _orderRepo.getAllOrders();
      final custOrders = allOrders.where((o) {
        return o.customerPhone == customer.phone ||
            (customer.name.isNotEmpty && o.customerName.toLowerCase() == customer.name.toLowerCase());
      }).toList();

      custOrders.sort((a, b) => b.id!.compareTo(a.id!));

      if (mounted) {
        setState(() {
          _selectedCustomerOrders = custOrders;
          _isLoadingOrders = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingOrders = false);
      }
    }
  }

  Future<void> _launchWhatsApp(String phone, [String? message]) async {
    String formattedPhone = phone.replaceAll(RegExp(r'[\s\-()]+'), '');
    if (formattedPhone.startsWith('0')) {
      formattedPhone = '62${formattedPhone.substring(1)}';
    } else if (formattedPhone.startsWith('+')) {
      formattedPhone = formattedPhone.substring(1);
    }

    final msg = message ?? 'Halo Kak ${_selectedCustomer?.name ?? ""}, terima kasih telah mempercayakan laundry Anda pada kami.';
    final url = Uri.parse('https://wa.me/$formattedPhone?text=${Uri.encodeComponent(msg)}');

    try {
      if (await canLaunchUrl(url)) {
        await launchUrl(url, mode: LaunchMode.externalApplication);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Tidak dapat membuka WhatsApp')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error WhatsApp: $e')),
        );
      }
    }
  }

  Future<void> _addOrEditCustomer([Customer? customer]) async {
    final nameCtrl = TextEditingController(text: customer?.name);
    final phoneCtrl = TextEditingController(
      text: (customer?.phone ?? '').replaceAll('+62', '').replaceAll('^0+', ''),
    );
    final addressCtrl = TextEditingController(text: customer?.address);

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(customer == null ? Icons.person_add_rounded : Icons.edit_rounded, color: AppColors.primary),
            const SizedBox(width: 8),
            Text(customer == null ? 'Tambah Pelanggan' : 'Edit Pelanggan', style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Nama Lengkap',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'Nomor WhatsApp',
                  prefixText: '+62 ',
                  hintText: '8123456789',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: addressCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Alamat (Opsional)',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) {
                ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Nama wajib diisi')));
                return;
              }

              String p = phoneCtrl.text.trim();
              if (p.isNotEmpty) {
                if (p.startsWith('0')) p = p.substring(1);
                p = '+62$p';
              }

              if (customer == null) {
                await _db.insertCustomer(Customer(
                  name: nameCtrl.text.trim(),
                  phone: p,
                  address: addressCtrl.text.trim(),
                  createdAt: DateTime.now(),
                ).toMap());
              } else {
                await _db.updateCustomer(customer.copyWith(
                  name: nameCtrl.text.trim(),
                  phone: p,
                  address: addressCtrl.text.trim(),
                ).toMap());
              }

              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: const Text('Simpan', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (saved == true) {
      _loadCustomers();
    }
  }

  Future<void> _deleteCustomer(Customer customer) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Pelanggan'),
        content: Text('Apakah Anda yakin ingin menghapus data "${customer.name}"? Riwayat nota yang sudah ada tidak akan terhapus.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true && customer.id != null) {
      await _db.deleteCustomer(customer.id!);
      _loadCustomers();
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalSpent = _selectedCustomerOrders.fold<int>(0, (sum, o) => sum + o.totalAmount);
    final unpaidOrders = _selectedCustomerOrders.where((o) => !o.isPaid).toList();
    final totalDebt = unpaidOrders.fold<int>(0, (sum, o) => sum + (o.totalAmount - o.paidAmount));

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Data Pelanggan & CRM Terpadu', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        actions: [
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => _addOrEditCustomer(),
            icon: const Icon(Icons.person_add_rounded, size: 16),
            label: const Text('Tambah Pelanggan', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Row(
              children: [
                // =========================================================
                // MASTER PANE (320px List)
                // =========================================================
                Container(
                  width: 320,
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    border: Border(right: BorderSide(color: AppColors.border)),
                  ),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(12.0),
                        child: TextField(
                          controller: _searchController,
                          decoration: InputDecoration(
                            hintText: 'Cari nama / WhatsApp...',
                            prefixIcon: const Icon(Icons.search, size: 18, color: AppColors.primary),
                            isDense: true,
                            contentPadding: const EdgeInsets.all(10),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const Divider(height: 1, color: AppColors.border),

                      Expanded(
                        child: _filteredCustomers.isEmpty
                            ? const Center(
                                child: Text('Tidak ada pelanggan', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                              )
                            : ListView.separated(
                                itemCount: _filteredCustomers.length,
                                separatorBuilder: (_, __) => const Divider(height: 1, color: AppColors.border),
                                itemBuilder: (context, index) {
                                  final cust = _filteredCustomers[index];
                                  final isSelected = _selectedCustomer?.id == cust.id;

                                  return ListTile(
                                    selected: isSelected,
                                    selectedTileColor: AppColors.primary.withValues(alpha: 0.08),
                                    leading: CircleAvatar(
                                      backgroundColor: isSelected ? AppColors.primary : AppColors.surfaceAlt,
                                      foregroundColor: isSelected ? Colors.white : AppColors.textPrimary,
                                      radius: 18,
                                      child: Text(
                                        cust.name.isNotEmpty ? cust.name[0].toUpperCase() : '?',
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                      ),
                                    ),
                                    title: Text(
                                      cust.name,
                                      style: TextStyle(
                                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                        fontSize: 13,
                                        color: isSelected ? AppColors.primary : AppColors.textPrimary,
                                      ),
                                    ),
                                    subtitle: Text(
                                      cust.phone.isNotEmpty ? cust.phone : 'Tanpa No HP',
                                      style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                                    ),
                                    onTap: () => _selectCustomer(cust),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),

                // =========================================================
                // DETAIL PANE (Remaining Width)
                // =========================================================
                Expanded(
                  child: _selectedCustomer == null
                      ? const Center(child: Text('Pilih pelanggan untuk melihat detail'))
                      : Container(
                          color: AppColors.background,
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Customer Header Card
                              Container(
                                padding: const EdgeInsets.all(18),
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 28,
                                      backgroundColor: AppColors.primary,
                                      child: Text(
                                        _selectedCustomer!.name.isNotEmpty ? _selectedCustomer!.name[0].toUpperCase() : '?',
                                        style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Text(
                                                _selectedCustomer!.name,
                                                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                                              ),
                                              const SizedBox(width: 10),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: AppColors.primaryBg,
                                                  borderRadius: BorderRadius.circular(6),
                                                ),
                                                child: const Text('Member Reguler', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.primaryDark)),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Row(
                                            children: [
                                              const Icon(Icons.phone_iphone_rounded, size: 14, color: AppColors.textSecondary),
                                              const SizedBox(width: 4),
                                              Text(_selectedCustomer!.phone, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                                              if (_selectedCustomer!.address != null && _selectedCustomer!.address!.isNotEmpty) ...[
                                                const SizedBox(width: 16),
                                                const Icon(Icons.location_on_outlined, size: 14, color: AppColors.textSecondary),
                                                const SizedBox(width: 4),
                                                Text(_selectedCustomer!.address!, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                                              ],
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    Row(
                                      children: [
                                        if (_selectedCustomer!.phone.isNotEmpty)
                                          ElevatedButton.icon(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: AppColors.success,
                                              foregroundColor: Colors.white,
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                            ),
                                            onPressed: () => _launchWhatsApp(_selectedCustomer!.phone),
                                            icon: const Icon(Icons.chat_rounded, size: 16),
                                            label: const Text('WhatsApp', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                          ),
                                        const SizedBox(width: 8),
                                        OutlinedButton.icon(
                                          onPressed: () => _addOrEditCustomer(_selectedCustomer),
                                          icon: const Icon(Icons.edit_outlined, size: 16),
                                          label: const Text('Edit', style: TextStyle(fontSize: 12)),
                                        ),
                                        const SizedBox(width: 8),
                                        IconButton(
                                          icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                                          onPressed: () => _deleteCustomer(_selectedCustomer!),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 16),

                              // KPI Mini Stats
                              Row(
                                children: [
                                  Expanded(
                                    child: _buildKpiCard('Total Belanja', formatRp(totalSpent), Icons.account_balance_wallet_rounded, AppColors.primary),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: _buildKpiCard('Total Transaksi', '${_selectedCustomerOrders.length} Nota', Icons.receipt_long_rounded, AppColors.secondary),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: _buildKpiCard('Sisa Hutang / Tagihan', formatRp(totalDebt), Icons.money_off_rounded, totalDebt > 0 ? AppColors.danger : AppColors.success),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),

                              // Order History Data Grid
                              const Text('Riwayat Nota & Status Pakaian', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                              const SizedBox(height: 10),

                              Expanded(
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: AppColors.surface,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: _isLoadingOrders
                                      ? const Center(child: CircularProgressIndicator())
                                      : _selectedCustomerOrders.isEmpty
                                          ? const Center(
                                              child: Text('Belum ada riwayat transaksi untuk pelanggan ini', style: TextStyle(color: AppColors.textMuted)),
                                            )
                                          : ListView.separated(
                                              itemCount: _selectedCustomerOrders.length,
                                              separatorBuilder: (_, __) => const Divider(height: 1, color: AppColors.border),
                                              itemBuilder: (context, index) {
                                                final order = _selectedCustomerOrders[index];
                                                final itemsText = order.items.map((it) => '${it.itemName} (${it.quantityDecimal > 0 ? it.quantityDecimal : it.quantity}${it.unit})').join(', ');

                                                return ListTile(
                                                  title: Row(
                                                    children: [
                                                      Text(
                                                        'Invoice #${order.id}',
                                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.textPrimary),
                                                      ),
                                                      const SizedBox(width: 10),
                                                      Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                        decoration: BoxDecoration(
                                                          color: order.isPaid ? AppColors.successBg : AppColors.dangerBg,
                                                          borderRadius: BorderRadius.circular(4),
                                                        ),
                                                        child: Text(
                                                          order.isPaid ? 'LUNAS' : 'BELUM LUNAS',
                                                          style: TextStyle(
                                                            fontSize: 9,
                                                            fontWeight: FontWeight.bold,
                                                            color: order.isPaid ? AppColors.successDark : AppColors.dangerDark,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  subtitle: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      const SizedBox(height: 2),
                                                      Text(itemsText, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
                                                      Text(DateFormat('dd/MM/yyyy HH:mm').format(order.orderDate), style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
                                                    ],
                                                  ),
                                                  trailing: Text(
                                                    formatRp(order.totalAmount),
                                                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.primary),
                                                  ),
                                                );
                                              },
                                            ),
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
    );
  }

  Widget _buildKpiCard(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                const SizedBox(height: 2),
                Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
