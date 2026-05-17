import 'package:flutter/material.dart';
import '../../database/models/transaction_model.dart';
import '../../transactions/transaction_repository.dart';
import '../../transactions/order_repository.dart';
import '../../database/models/order_model.dart';
import '../../database/models/customer_model.dart';
import '../../database/models/database_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'payment_screen.dart';
import 'receipt_screen.dart';
import '../../utils/currency_format.dart';

class PesanGosokPage extends StatefulWidget {
  @override
  _PesanGosokPageState createState() => _PesanGosokPageState();
}

class _PesanGosokPageState extends State<PesanGosokPage> {
  final TransactionRepository _repository = TransactionRepository();
  final OrderRepository _orderRepository = OrderRepository();
  List<TransactionModel> _items = [];
  Map<int, double> _weights = {};
  Map<int, String> _notes = {};
  bool _isLoading = true;
  bool _isSubmitting = false;
  final TextEditingController _customerNameController = TextEditingController();
  final TextEditingController _customerPhoneController = TextEditingController();
  bool _isPaid = false;
  List<Customer> _allCustomers = [];
  Customer? _selectedCustomer;
  final DatabaseHelper _databaseHelper = DatabaseHelper.instance;

  @override
  void initState() {
    super.initState();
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
      _items = items.where((item) => item.type == TransactionType.iron).toList();
      _isLoading = false;
    });
  }

  Future<void> _showNoteDialog(int itemId) async {
    final controller = TextEditingController(text: _notes[itemId] ?? '');
    
    return showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Tambah Catatan'),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(
            hintText: 'Masukkan catatan...',
            border: OutlineInputBorder(),
          ),
          maxLines: 3,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Batal'),
          ),
          TextButton(
            onPressed: () {
              setState(() {
                _notes[itemId] = controller.text;
              });
              Navigator.pop(context);
            },
            child: Text('Simpan'),
          ),
        ],
      ),
    );
  }

  Future<void> _updateWeight(int itemId) async {
    final controller = TextEditingController(
      text: _weights[itemId]?.toString() ?? '',
    );
    
    return showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Masukkan Berat'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            hintText: 'Berat dalam kg',
            border: OutlineInputBorder(),
            suffixText: 'kg',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Batal'),
          ),
          TextButton(
            onPressed: () {
              final weight = double.tryParse(controller.text);
              if (weight != null && weight > 0) {
                setState(() {
                  _weights[itemId] = weight;
                });
                Navigator.pop(context);
              }
            },
            child: Text('Simpan'),
          ),
        ],
      ),
    );
  }

  int _calculateTotal() {
    return _items.fold(0, (total, item) {
      final weight = _weights[item.id] ?? 0;
      return total + (item.harga * weight).round();
    });
  }

  Future<void> _submitOrder(String paymentMode) async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);

    try {
    if (_customerNameController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Nama pelanggan harus diisi')),
      );
      return;
    }

    if (_weights.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Belum ada item yang dipilih')),
      );
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getInt('user_id');
    if (userId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Sesi telah berakhir, silakan login kembali')),
      );
      return;
    }

    // Create order items
    final orderItems = _items
        .where((item) => _weights[item.id] != null && _weights[item.id]! > 0)
        .map((item) => OrderItem(
              itemId: item.id!,
              itemName: item.nama,
              quantity: 1,
              price: (item.harga * (_weights[item.id] ?? 0)).round(),
              note: '${_weights[item.id]} kg${_notes[item.id] != null ? ' - ${_notes[item.id]}' : ''}',
            ))
        .toList();

    if (orderItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Tidak ada item yang dipilih')),
      );
      return;
    }

    final totalAmount = _calculateTotal();
    
    // BAYAR SETENGAH: ask partial amount early
    int paidAmount = 0;
    if (paymentMode == 'bayar_setengah') {
      final inputAmount = await _showPartialPaymentDialog(totalAmount);
      if (inputAmount == null || inputAmount <= 0) return;
      paidAmount = inputAmount;
    }

    final orderId = await _orderRepository.createOrder(
      _customerNameController.text,
      orderItems,
      totalAmount,
      userId,
      customerPhone: _customerPhoneController.text.trim(),
    );

    if (orderId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal membuat pesanan')),
      );
      return;
    }

    final order = await _orderRepository.getOrder(orderId);
    if (order == null) return;

    final dbHelper = DatabaseHelper.instance;

    // === BELUM BAYAR ===
    if (paymentMode == 'belum_bayar') {
      final unpaidOrder = order.copyWith(isPaid: false, paidAmount: 0, paymentMethod: 'none');
      await dbHelper.updateOrder(unpaidOrder);

      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Pesanan berhasil dibuat')));
      _customerNameController.clear();
      _customerPhoneController.clear();
      setState(() {
        _weights.clear();
        _notes.clear();
      });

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

    // === BAYAR SETENGAH ===
    if (paymentMode == 'bayar_setengah') {
      final partialOrder = order.copyWith(isPaid: false, paidAmount: paidAmount, paymentMethod: 'none');
      await dbHelper.updateOrder(partialOrder);

      final paymentSuccess = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (context) => PaymentScreen(order: partialOrder.copyWith(totalAmount: paidAmount)),
        ),
      );

      if (paymentSuccess != true) {
        await _orderRepository.deleteOrder(orderId);
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Pembayaran dibatalkan')));
        return;
      }

      final updatedOrder = await _orderRepository.getOrder(orderId);
      final finalOrder = (updatedOrder ?? partialOrder).copyWith(
        isPaid: false,
        paidAmount: paidAmount,
        totalAmount: totalAmount,
      );
      await dbHelper.updateOrder(finalOrder);

      _customerNameController.clear();
      _customerPhoneController.clear();
      setState(() {
        _weights.clear();
        _notes.clear();
      });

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

    // === LUNAS ===
    final paymentSuccess = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => PaymentScreen(order: order),
      ),
    );

    if (paymentSuccess != true) {
      await _orderRepository.deleteOrder(orderId);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Pembayaran dibatalkan')));
      return;
    }

    final paidOrder = await _orderRepository.getOrder(orderId);
    if (paidOrder != null) {
      final fullPaidOrder = paidOrder.copyWith(isPaid: true, paidAmount: totalAmount);
      await dbHelper.updateOrder(fullPaidOrder);

      _customerNameController.clear();
      _customerPhoneController.clear();
      setState(() {
        _weights.clear();
        _notes.clear();
      });

      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (context) => ReceiptScreen(
              order: fullPaidOrder,
              isPaid: true,
              paymentMethod: fullPaidOrder.paymentMethod,
              paidAmount: totalAmount,
            ),
          ),
        );
      }
    }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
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
    return Scaffold(
      appBar: AppBar(
        title: Text('Pesan Gosok'),
        backgroundColor: const Color.fromARGB(255, 252, 252, 252),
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
                    itemCount: _items.length,
                    padding: EdgeInsets.symmetric(horizontal: 16.0),
                    itemBuilder: (context, index) {
                      final item = _items[index];
                      final weight = _weights[item.id] ?? 0;
                      final hasNote = _notes[item.id]?.isNotEmpty ?? false;
                      
                      return Card(
                        margin: EdgeInsets.only(bottom: 8.0),
                        child: ListTile(
                          title: Text(item.nama),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${formatRp(item.harga)}/kg'),
                              if (weight > 0)
                                Text(
                                  'Total: ${formatRp((item.harga * weight).round())} (${weight}kg)',
                                  style: TextStyle(color: Colors.blue),
                                ),
                              if (hasNote)
                                Text(
                                  'Catatan: ${_notes[item.id]}',
                                  style: TextStyle(
                                    fontStyle: FontStyle.italic,
                                    color: Colors.grey[600],
                                  ),
                                ),
                            ],
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: Icon(Icons.edit_note),
                                onPressed: () => _showNoteDialog(item.id!),
                              ),
                              TextButton(
                                onPressed: () => _updateWeight(item.id!),
                                child: Text(
                                  weight > 0 ? '${weight}kg' : 'Set Berat',
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Container(
                  padding: EdgeInsets.all(16.0),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black12,
                        blurRadius: 4,
                        offset: Offset(0, -2),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Total:', style: TextStyle(fontSize: 18)),
                          Text(
                            '${formatRp(_calculateTotal())}',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.indigo,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 16),
                      // 3 Payment Buttons
                      Row(
                        children: [
                          // Belum Bayar
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _weights.isNotEmpty && !_isSubmitting ? () => _submitOrder('belum_bayar') : null,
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
                              onPressed: _weights.isNotEmpty && !_isSubmitting ? () => _submitOrder('bayar_setengah') : null,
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
                              onPressed: _weights.isNotEmpty && !_isSubmitting ? () => _submitOrder('lunas') : null,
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
                ),
              ],
            ),
    );
  }
}
