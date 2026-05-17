import 'package:flutter/material.dart';
import '../../database/models/transaction_model.dart';
import '../../transactions/transaction_repository.dart';
import '../../transactions/order_repository.dart';
import '../../database/models/order_model.dart';
import '../../database/models/customer_model.dart';
// payment_model import removed (unused)
import 'payment_screen.dart';
import 'receipt_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../database/models/database_helper.dart';
import '../../utils/currency_format.dart';

class PesanPage extends StatefulWidget {
  @override
  _PesanPageState createState() => _PesanPageState();
}

class _PesanPageState extends State<PesanPage> {
  final TransactionRepository _repository = TransactionRepository();
  final OrderRepository _orderRepository = OrderRepository();
  late DatabaseHelper _databaseHelper;
  List<TransactionModel> _items = [];
  Map<int, int> _quantities = {};
  Map<int, String> _notes = {};
  bool _isLoading = true;
  bool _isPaid = false;
  bool _isSubmitting = false;
  final TextEditingController _customerNameController = TextEditingController();
  final TextEditingController _customerPhoneController = TextEditingController();
  List<Customer> _allCustomers = [];
  Customer? _selectedCustomer;

  @override
  void initState() {
    super.initState();
    _databaseHelper = DatabaseHelper.instance;
    _loadItems();
    _loadCustomers();
  }

  Future<void> _loadCustomers() async {
    final data = await _databaseHelper.getAllCustomers();
    setState(() {
      _allCustomers = data.map((e) => Customer.fromMap(e)).toList();
    });
  }

  void _onCustomerSelected(Customer customer) {
    setState(() {
      _selectedCustomer = customer;
      _customerNameController.text = customer.name;
      _customerPhoneController.text = customer.phone;
    });
  }

  Future<void> _showCustomerPicker() async {
    final searchController = TextEditingController();
    List<Customer> filtered = _allCustomers;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => Container(
          height: MediaQuery.of(context).size.height * 0.7,
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Pilih Pelanggan', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  IconButton(
                    icon: const Icon(Icons.add_circle, color: Colors.blue),
                    onPressed: () async {
                      final added = await _quickAddCustomer();
                      if (added != null) {
                        await _loadCustomers();
                        _onCustomerSelected(added);
                        Navigator.pop(ctx);
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: searchController,
                decoration: InputDecoration(
                  hintText: 'Cari nama atau No. WA...',
                  prefixIcon: const Icon(Icons.search),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onChanged: (val) {
                  setModalState(() {
                    filtered = _allCustomers.where((c) => 
                      c.name.toLowerCase().contains(val.toLowerCase()) || 
                      c.phone.contains(val)).toList();
                  });
                },
              ),
              const SizedBox(height: 16),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(child: Text('Pelanggan tidak ditemukan'))
                    : ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final c = filtered[index];
                          return ListTile(
                            leading: CircleAvatar(child: Text(c.name[0])),
                            title: Text(c.name),
                            subtitle: Text(c.phone),
                            onTap: () {
                              _onCustomerSelected(c);
                              Navigator.pop(ctx);
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<Customer?> _quickAddCustomer() async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tambah Pelanggan Baru'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Nama')),
            TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Nomor WhatsApp (Opsional)', prefixText: '+62 ', hintText: '812...')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () {
              if (nameCtrl.text.trim().isNotEmpty) Navigator.pop(ctx, true);
            }, 
            child: const Text('Tambah')
          ),
        ],
      ),
    );

    if (confirm == true) {
      String finalPhone = phoneCtrl.text.trim();
      if (finalPhone.isNotEmpty) {
        if (finalPhone.startsWith('0')) finalPhone = finalPhone.substring(1);
        finalPhone = '+62$finalPhone';
      }

      final id = await _databaseHelper.insertCustomer(Customer(
        name: nameCtrl.text.trim(),
        phone: finalPhone,
        createdAt: DateTime.now(),
      ).toMap());
      return Customer(id: id, name: nameCtrl.text.trim(), phone: finalPhone, createdAt: DateTime.now());
    }
    return null;
  }

  Future<void> _loadItems() async {
    setState(() {
      _isLoading = true;
    });
    
    final items = await _repository.getAllTransactions();
    setState(() {
      // Only show laundry items (type == item)
      _items = items.where((item) => item.type == TransactionType.item).toList();
      // Initialize quantities to 0 for each item
      for (var item in _items) {
        _quantities[item.id ?? 0] = 0;
      }
      _isLoading = false;
    });
  }

  Future<void> _showNoteDialog(int itemId) async {
    final TextEditingController noteController = TextEditingController(text: _notes[itemId] ?? '');
    
    return showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Tambah Catatan'),
        content: TextField(
          controller: noteController,
          decoration: InputDecoration(
            hintText: 'Masukkan catatan...',
            border: OutlineInputBorder(),
          ),
          maxLines: 3,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('Batal'),
          ),
          TextButton(
            onPressed: () {
              setState(() {
                if (noteController.text.trim().isEmpty) {
                  _notes.remove(itemId);
                } else {
                  _notes[itemId] = noteController.text.trim();
                }
              });
              Navigator.of(context).pop();
            },
            child: Text('Simpan'),
          ),
        ],
      ),
    );
  }

  Future<void> _updateQuantity(int? itemId, bool increment) async {
    if (itemId == null) return;
    
    if (increment) {
      // Check stock before incrementing
      final TransactionModel? item = _items.firstWhere((item) => item.id == itemId);
      if (item == null) return;

      if (!item.isUnlimitedStock && (item.stock ?? 0) <= (_quantities[itemId] ?? 0)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Stok tidak mencukupi')),
        );
        return;
      }
    }

    setState(() {
      if (increment) {
        _quantities[itemId] = (_quantities[itemId] ?? 0) + 1;
      } else if ((_quantities[itemId] ?? 0) > 0) {
        _quantities[itemId] = (_quantities[itemId] ?? 0) - 1;
        if (_quantities[itemId] == 0) {
          _notes.remove(itemId); // Remove note when quantity becomes 0
        }
      }
    });
  }

  int _calculateTotal() {
    int total = 0;
    for (var item in _items) {
      total += (item.harga * (_quantities[item.id ?? 0] ?? 0));
    }
    return total;
  }

  int _calculateTotalItems() {
    return _quantities.values.fold(0, (sum, quantity) => sum + quantity);
  }

  Future<void> _submitOrder(String paymentMode) async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);

    try {
    if (_customerNameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Mohon isi nama pemesan')),
      );
      return;
    }
    
    // Check stock availability for all items
    for (var item in _items) {
      final quantity = _quantities[item.id ?? 0] ?? 0;
      if (quantity > 0 && !item.isUnlimitedStock) {
        if ((item.stock ?? 0) < quantity) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Stok ${item.nama} tidak mencukupi (Tersedia: ${item.stock}, Diminta: $quantity)'),
              duration: Duration(seconds: 3),
            ),
          );
          return;
        }
      }
    }

    final total = _calculateTotal();
    final items = _quantities.entries
        .where((entry) => entry.value > 0)
        .map((entry) {
          final item = _items.firstWhere((item) => item.id == entry.key);
          return OrderItem(
            itemId: entry.key,
            itemName: item.nama,
            quantity: entry.value,
            price: item.harga,
            note: _notes[entry.key],
          );
        })
        .toList();

    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getInt('user_id');
    if (userId == null) {
      Navigator.of(context).pushReplacementNamed('/');
      return;
    }

    // Create initial order
    final orderId = await _orderRepository.createOrder(
      _customerNameController.text.trim(),
      items,
      total,
      userId,
      customerPhone: _customerPhoneController.text.trim(),
    );

    if (orderId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan pesanan')),
      );
      return;
    }

    // Get the created order
    final order = await _orderRepository.getOrder(orderId);
    if (order == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mendapatkan detail pesanan')),
      );
      return;
    }

    // === BAYAR SETENGAH: ask partial amount ===
    int paidAmount = 0;
    if (paymentMode == 'bayar_setengah') {
      final inputAmount = await _showPartialPaymentDialog(total);
      if (inputAmount == null || inputAmount <= 0) {
        // Cancelled
        await _orderRepository.deleteOrder(orderId);
        return;
      }
      paidAmount = inputAmount;
    }

    // === BELUM BAYAR: skip payment, go straight to receipt ===
    if (paymentMode == 'belum_bayar') {
      final unpaidOrder = order.copyWith(isPaid: false, paidAmount: 0, paymentMethod: 'none');
      await _databaseHelper.updateOrder(unpaidOrder);

      // Update stocks
      if (!await _updateStocks(orderId)) return;

      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (context) => ReceiptScreen(
              order: unpaidOrder,
              isPaid: false,
              paymentMethod: 'none',
              paidAmount: 0,
            ),
          ),
        );
      }
      return;
    }

    // === BAYAR SETENGAH: save partial, go to payment for partial amount ===
    if (paymentMode == 'bayar_setengah') {
      final partialOrder = order.copyWith(isPaid: false, paidAmount: paidAmount, paymentMethod: 'none');
      await _databaseHelper.updateOrder(partialOrder);

      // Show payment screen for the partial amount
      final paymentSuccess = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (context) => PaymentScreen(
            order: partialOrder.copyWith(totalAmount: paidAmount),
          ),
        ),
      );

      if (paymentSuccess != true) {
        await _orderRepository.deleteOrder(orderId);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Pembayaran dibatalkan')));
        }
        return;
      }

      // Re-fetch to get payment method
      final updatedOrder = await _orderRepository.getOrder(orderId);
      final finalOrder = (updatedOrder ?? partialOrder).copyWith(
        isPaid: false,
        paidAmount: paidAmount,
        totalAmount: total,
      );
      await _databaseHelper.updateOrder(finalOrder);

      // Update stocks
      if (!await _updateStocks(orderId)) return;

      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (context) => ReceiptScreen(
              order: finalOrder,
              isPaid: false,
              paymentMethod: finalOrder.paymentMethod,
              paidAmount: paidAmount,
            ),
          ),
        );
      }
      return;
    }

    // === LUNAS: full payment flow ===
    final paymentSuccess = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => PaymentScreen(order: order),
      ),
    );

    if (paymentSuccess != true) {
      await _orderRepository.deleteOrder(orderId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Pembayaran dibatalkan')));
      }
      return;
    }

    final paidOrder = await _orderRepository.getOrder(orderId);
    if (paidOrder == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal mendapatkan data pesanan')));
      return;
    }

    // Mark as fully paid
    final fullPaidOrder = paidOrder.copyWith(isPaid: true, paidAmount: total);
    await _databaseHelper.updateOrder(fullPaidOrder);

    // Update stocks
    if (!await _updateStocks(orderId)) return;

    if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (context) => ReceiptScreen(
            order: fullPaidOrder,
            isPaid: true,
            paymentMethod: fullPaidOrder.paymentMethod,
            paidAmount: total,
          ),
        ),
      );
    }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<bool> _updateStocks(int orderId) async {
    bool allOk = true;
    for (var entry in _quantities.entries.where((e) => e.value > 0)) {
      final success = await _repository.decreaseStock(entry.key, entry.value);
      if (!success) {
        allOk = false;
        break;
      }
    }
    if (!allOk) {
      await _orderRepository.deleteOrder(orderId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memperbarui stok. Pesanan dibatalkan.')),
        );
      }
    }
    return allOk;
  }

  Future<int?> _showPartialPaymentDialog(int total) {
    final controller = TextEditingController();
    return showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Bayar Setengah'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Total: ${formatRp(total)}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            SizedBox(height: 16),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Jumlah yang dibayar',
                prefixText: 'Rp ',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: Text('Batal', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              final amount = int.tryParse(controller.text) ?? 0;
              if (amount <= 0) {
                ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('Masukkan jumlah yang valid')));
                return;
              }
              if (amount >= total) {
                ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('Untuk bayar penuh, gunakan tombol "Bayar Lunas"')));
                return;
              }
              Navigator.pop(ctx, amount);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
            child: Text('Lanjut Bayar', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = _calculateTotal();
    final totalItems = _calculateTotalItems();

    return Scaffold(
      appBar: AppBar(
        title: Text('Order Nyuci'),
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: InkWell(
                    onTap: _showCustomerPicker,
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.blue.withOpacity(0.3)),
                        boxShadow: [BoxShadow(color: Colors.blue.withOpacity(0.05), blurRadius: 10)],
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: Colors.blue.withOpacity(0.1),
                            child: Icon(Icons.person, color: Colors.blue),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _customerNameController.text.isEmpty ? 'Pilih Pelanggan' : _customerNameController.text,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                    color: _customerNameController.text.isEmpty ? Colors.grey : Colors.black,
                                  ),
                                ),
                                if (_customerPhoneController.text.isNotEmpty)
                                  Text(_customerPhoneController.text, style: TextStyle(color: Colors.grey[600], fontSize: 14)),
                              ],
                            ),
                          ),
                          const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: EdgeInsets.all(16),
                    itemCount: _items.length,
                    itemBuilder: (context, index) {
                      final item = _items[index];
                      final quantity = _quantities[item.id ?? 0] ?? 0;

                      return Card(
                        margin: EdgeInsets.only(bottom: 8),
                        child: Column(
                          children: [
                            ListTile(
                              title: Text(item.nama),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Harga: ${formatRp(item.harga)}'),
                                  if (_notes[item.id]?.isNotEmpty == true)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        'Catatan: ${_notes[item.id]}',
                                        style: TextStyle(
                                          fontStyle: FontStyle.italic,
                                          color: Colors.grey[600],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (quantity > 0)
                                    IconButton(
                                      icon: Icon(Icons.note_add),
                                      onPressed: () => _showNoteDialog(item.id ?? 0),
                                      tooltip: 'Tambah Catatan',
                                    ),
                                  IconButton(
                                    icon: Icon(Icons.remove),
                                    onPressed: () => _updateQuantity(item.id, false),
                                  ),
                                  Text('$quantity'),
                                  IconButton(
                                    icon: Icon(Icons.add),
                                    onPressed: () => _updateQuantity(item.id, true),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                Container(
                  padding: EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.grey.withOpacity(0.2),
                        spreadRadius: 1,
                        blurRadius: 4,
                        offset: Offset(0, -2),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Total Items:', style: TextStyle(fontSize: 16)),
                          Text('$totalItems pcs', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Total Harga:', style: TextStyle(fontSize: 18)),
                          Text('${formatRp(total)}', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.green)),
                        ],
                      ),
                      SizedBox(height: 16),
                      // 3 Payment Buttons
                      Row(
                        children: [
                          // Belum Bayar
                          Expanded(
                            child: OutlinedButton(
                              onPressed: totalItems > 0 && !_isSubmitting ? () => _submitOrder('belum_bayar') : null,
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(color: Colors.red),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                padding: EdgeInsets.symmetric(vertical: 14),
                              ),
                              child: Text('Belum\nBayar', textAlign: TextAlign.center, style: TextStyle(color: Colors.red, fontSize: 12, fontWeight: FontWeight.bold)),
                            ),
                          ),
                          SizedBox(width: 8),
                          // Bayar Setengah
                          Expanded(
                            child: OutlinedButton(
                              onPressed: totalItems > 0 && !_isSubmitting ? () => _submitOrder('bayar_setengah') : null,
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(color: Colors.orange),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                padding: EdgeInsets.symmetric(vertical: 14),
                              ),
                              child: Text('Bayar\nSetengah', textAlign: TextAlign.center, style: TextStyle(color: Colors.orange, fontSize: 12, fontWeight: FontWeight.bold)),
                            ),
                          ),
                          SizedBox(width: 8),
                          // Bayar Lunas
                          Expanded(
                            child: ElevatedButton(
                              onPressed: totalItems > 0 && !_isSubmitting ? () => _submitOrder('lunas') : null,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                padding: EdgeInsets.symmetric(vertical: 14),
                              ),
                              child: Text('Bayar\nLunas', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                )
              ],
            ),
    );
  }
}