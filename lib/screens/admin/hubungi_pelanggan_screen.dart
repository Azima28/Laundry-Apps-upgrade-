import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../database/models/database_helper.dart';
import '../../database/models/order_model.dart';
import '../../transactions/order_repository.dart';
import 'dart:async';

class HubungiPelangganScreen extends StatefulWidget {
  const HubungiPelangganScreen({Key? key}) : super(key: key);

  @override
  State<HubungiPelangganScreen> createState() => _HubungiPelangganScreenState();
}

class _HubungiPelangganScreenState extends State<HubungiPelangganScreen> {
  final OrderRepository _orderRepo = OrderRepository();
  final DatabaseHelper _db = DatabaseHelper.instance;
  List<Order> _readyOrders = [];
  bool _isLoading = true;
  Timer? _refreshTimer;
  String _selectedFilter = 'Semua'; // 'Semua', 'Cucian', 'Gosok'

  // Colors matching dashboard
  final Color primaryColor = const Color(0xFF4E80EE);
  final Color secondaryColor = const Color(0xFF7CA0F3);
  final Color backgroundColor = const Color(0xFFF5F7FA);

  @override
  void initState() {
    super.initState();
    _loadReadyOrders();
    _refreshTimer = Timer.periodic(const Duration(seconds: 15), (_) => _loadReadyOrders());
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadReadyOrders() async {
    if (!mounted) return;

    try {
      final allOrders = await _orderRepo.getAllOrders();
      // Filter out completed and cancelled orders
      final activeOrders = allOrders.where((o) => 
        o.status.toLowerCase() != 'completed' && 
        o.status.toLowerCase() != 'cancelled'
      ).toList();

      List<Order> readyOrders = [];
      final db = await _db.database;

      for (var order in activeOrders) {
        // Cek total qty cuci & pengering
        int totalWashingDryingQty = 0;
        bool hasGosok = false;

        for (var item in order.items) {
          String name = item.itemName.toLowerCase();
          bool hasCuci = item.machineType == 'cuci' || name.contains('cuci') || name.contains('wash');
          bool hasPengering = item.machineType == 'pengering' || name.contains('kering') || name.contains('pengering') || name.contains('dry');
          
          if (hasCuci && hasPengering) {
            totalWashingDryingQty += (item.quantity * 2);
          } else if (hasCuci || hasPengering) {
            totalWashingDryingQty += item.quantity;
          }
          
          if (name.contains('gosok')) {
            hasGosok = true;
          }
        }

        // Jika order hanya berisi gosok (totalWashingDryingQty == 0)
        if (totalWashingDryingQty == 0 && hasGosok) {
          // Jika nomor WA kosong, coba cari dari tabel pelanggan
          if (order.customerPhone == null || order.customerPhone!.isEmpty) {
            final customerRes = await db.query('customers', where: 'name = ?', whereArgs: [order.customerName], orderBy: 'id DESC', limit: 1);
            if (customerRes.isNotEmpty) {
              final phone = customerRes.first['phone'] as String?;
              if (phone != null && phone.isNotEmpty) {
                order = order.copyWith(customerPhone: phone);
              }
            }
          }
          readyOrders.add(order);
          continue;
        }

        // Jika ada cuci/pengering, cek history machine usage
        final usageResult = await db.rawQuery(
          "SELECT COUNT(*) as cnt FROM machine_usage_history WHERE order_id = ? AND status = 'Success'",
          [order.id],
        );
        int usedQty = usageResult.isNotEmpty ? (usageResult[0]['cnt'] as int) : 0;

        if (usedQty >= totalWashingDryingQty) {
          // Jika nomor WA kosong, coba cari dari tabel pelanggan
          if (order.customerPhone == null || order.customerPhone!.isEmpty) {
            final customerRes = await db.query('customers', where: 'name = ?', whereArgs: [order.customerName], orderBy: 'id DESC', limit: 1);
            if (customerRes.isNotEmpty) {
              final phone = customerRes.first['phone'] as String?;
              if (phone != null && phone.isNotEmpty) {
                order = order.copyWith(customerPhone: phone);
              }
            }
          }
          readyOrders.add(order);
        }
      }

      // Sort by order date (oldest first)
      readyOrders.sort((a, b) => a.orderDate.compareTo(b.orderDate));

      if (mounted) {
        setState(() {
          _readyOrders = readyOrders;
          _isLoading = false;
        });
      }
    } catch (e) {
      print('Error loading ready orders: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _notifyCustomer(Order order) async {
    String? phone = order.customerPhone;
    if (phone == null || phone.isEmpty) {
      // Fallback: coba cari di tabel pelanggan berdasarkan nama
      final db = await DatabaseHelper.instance.database;
      final res = await db.query('customers', where: 'name = ?', whereArgs: [order.customerName], orderBy: 'id DESC', limit: 1);
      if (res.isNotEmpty) {
        phone = res.first['phone'] as String?;
      }
    }

    if (phone == null || phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No. WhatsApp pelanggan tidak tersedia')));
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hubungi Pelanggan?'),
        content: Text('Kirim pesan WhatsApp ke ${order.customerName} ($phone)?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Ya, Kirim')),
        ],
      ),
    );

    if (confirm == true) {
      String cleanPhone = phone!.replaceAll('+', '');
      if (cleanPhone.startsWith('0')) cleanPhone = '62' + cleanPhone.substring(1);
      
      final prefs = await SharedPreferences.getInstance();
      String template = prefs.getString('wa_template') ?? 'Halo Kak {name}, pesanan laundry/gosok Kakak sudah siap. Bisa segera diambil ya. Terima kasih! - Laundry App';
      String finalMsg = template.replaceAll('{name}', order.customerName);
      
      final msg = Uri.encodeComponent(finalMsg);
      final url = Uri.parse('https://wa.me/$cleanPhone?text=$msg');
      
      try {
        final launched = await launchUrl(url, mode: LaunchMode.externalApplication);
        if (!launched) {
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tidak dapat membuka WhatsApp. Pastikan WhatsApp terinstall.')));
        }
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal membuka WhatsApp: $e')));
      }
    }
  }

  Future<void> _markOrderCompleted(Order order) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Selesaikan Pesanan?'),
        content: const Text('Apakah pelanggan sudah mengambil pesanannya? Tindakan ini akan menyelesaikan pesanan.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Selesaikan')),
        ],
      ),
    );

    if (confirm == true) {
      await _orderRepo.updateOrderStatus(order.id!, 'Completed');
      await _loadReadyOrders();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pesanan diselesaikan')));
      }
    }
  }

  Future<void> _editPhoneNumber(Order order) async {
    final TextEditingController _phoneController = TextEditingController(text: order.customerPhone ?? '');

    final result = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Edit Nomor WhatsApp'),
          content: TextField(
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              hintText: 'Contoh: 081234567890',
              prefixIcon: const Icon(Icons.phone),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, _phoneController.text.trim()),
              child: const Text('Simpan'),
            ),
          ],
        );
      },
    );

    if (result != null) {
      // Perbarui nomor telepon di database (Tabel Orders)
      final db = await _db.database;
      await db.update(
        'orders',
        {'customer_phone': result},
        where: 'id = ?',
        whereArgs: [order.id],
      );

      // Coba perbarui juga di tabel pelanggan jika ada
      try {
        await db.update(
          'customers',
          {'phone': result},
          where: 'name = ?',
          whereArgs: [order.customerName],
        );
      } catch (e) {
        // Abaikan jika pelanggan tidak ada di tabel customers
      }

      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nomor berhasil diperbarui')));
      _loadReadyOrders(); // Refresh daftar
    }
  }

  /// Cek apakah order ini adalah order gosok saja (tidak ada cuci/pengering)
  bool _isGosokOrder(Order order) {
    for (var item in order.items) {
      String name = item.itemName.toLowerCase();
      bool hasCuci = item.machineType == 'cuci' || name.contains('cuci') || name.contains('wash');
      bool hasPengering = item.machineType == 'pengering' || name.contains('kering') || name.contains('pengering') || name.contains('dry');
      if (hasCuci || hasPengering) return false;
    }
    return true;
  }

  List<Order> get _filteredOrders {
    if (_selectedFilter == 'Gosok') {
      return _readyOrders.where((o) => _isGosokOrder(o)).toList();
    } else if (_selectedFilter == 'Cucian') {
      return _readyOrders.where((o) => !_isGosokOrder(o)).toList();
    }
    return _readyOrders;
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredOrders;
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        title: const Text('Hubungi Pelanggan', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
      ),
      body: Column(
        children: [
          // Filter dropdown
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: Colors.white,
            child: Row(
              children: [
                Icon(Icons.filter_list, color: Colors.grey[600], size: 20),
                const SizedBox(width: 10),
                Text('Kategori:', style: TextStyle(color: Colors.grey[700], fontWeight: FontWeight.w500)),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: backgroundColor,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: primaryColor.withValues(alpha: 0.3)),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedFilter,
                        isExpanded: true,
                        icon: Icon(Icons.keyboard_arrow_down, color: primaryColor),
                        style: TextStyle(color: Colors.grey[800], fontWeight: FontWeight.w600, fontSize: 14),
                        items: ['Semua', 'Cucian', 'Gosok'].map((v) {
                          IconData icon;
                          if (v == 'Cucian') {
                            icon = Icons.local_laundry_service;
                          } else if (v == 'Gosok') {
                            icon = Icons.iron;
                          } else {
                            icon = Icons.all_inclusive;
                          }
                          return DropdownMenuItem(value: v, child: Row(
                            children: [
                              Icon(icon, size: 18, color: primaryColor),
                              const SizedBox(width: 8),
                              Text(v),
                            ],
                          ));
                        }).toList(),
                        onChanged: (v) => setState(() => _selectedFilter = v!),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // Badge count
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: primaryColor,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text('${filtered.length}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          // Content
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.check_circle_outline, size: 80, color: Colors.grey[400]),
                            const SizedBox(height: 16),
                            Text(
                              _selectedFilter == 'Semua'
                                  ? 'Belum ada pesanan yang siap'
                                  : 'Tidak ada pesanan $_selectedFilter yang siap',
                              style: TextStyle(color: Colors.grey[600], fontSize: 16),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final order = filtered[index];
                          final isGosok = _isGosokOrder(order);
                          return Card(
                            margin: const EdgeInsets.only(bottom: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            elevation: 2,
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          order.customerName,
                                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: isGosok ? Colors.orange.withValues(alpha: 0.1) : Colors.green.withValues(alpha: 0.1),
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: Text(
                                          isGosok ? 'Gosok' : 'Cucian',
                                          style: TextStyle(color: isGosok ? Colors.orange : Colors.green, fontWeight: FontWeight.bold, fontSize: 12),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Icon(Icons.phone, size: 14, color: Colors.grey[600]),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          (order.customerPhone == null || order.customerPhone!.isEmpty) 
                                              ? 'Nomor tidak tersedia' 
                                              : order.customerPhone!, 
                                          style: TextStyle(
                                            color: (order.customerPhone == null || order.customerPhone!.isEmpty) ? Colors.red[300] : Colors.grey[600],
                                            fontStyle: (order.customerPhone == null || order.customerPhone!.isEmpty) ? FontStyle.italic : FontStyle.normal,
                                          )
                                        ),
                                      ),
                                      IconButton(
                                        icon: Icon(Icons.edit, size: 16, color: primaryColor),
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        onPressed: () => _editPhoneNumber(order),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Item Pesanan:',
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey[700]),
                                  ),
                                  const SizedBox(height: 4),
                                  ...order.items.map((item) => Text(
                                        '• ${item.quantity}x ${item.itemName}',
                                        style: TextStyle(fontSize: 13, color: Colors.grey[800]),
                                      )),
                                  const SizedBox(height: 16),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: ElevatedButton.icon(
                                          onPressed: () => _notifyCustomer(order),
                                          icon: const Icon(Icons.message, size: 18, color: Colors.white),
                                          label: const Text('Hubungi', style: TextStyle(color: Colors.white)),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.green,
                                            padding: const EdgeInsets.symmetric(vertical: 12),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: ElevatedButton(
                                          onPressed: () => _markOrderCompleted(order),
                                          child: const Text('Selesai', style: TextStyle(color: Colors.white)),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: primaryColor,
                                            padding: const EdgeInsets.symmetric(vertical: 12),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                          ),
                                        ),
                                      ),
                                    ],
                                  )
                                ],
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
