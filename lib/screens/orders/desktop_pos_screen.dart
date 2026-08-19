import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../database/models/customer_model.dart';
import '../../database/models/database_helper.dart';
import '../../database/models/order_model.dart';
import '../../database/models/transaction_model.dart';
import '../../transactions/order_repository.dart';
import '../../transactions/transaction_repository.dart';
import '../../utils/app_colors.dart';
import '../../utils/currency_format.dart';
import 'payment_screen.dart';
import 'receipt_screen.dart';

class CartItemModel {
  final TransactionModel product;
  double quantity;
  String unit;
  int unitPrice;
  String? note;
  String? perfume;

  CartItemModel({
    required this.product,
    required this.quantity,
    required this.unit,
    required this.unitPrice,
    this.note,
    this.perfume,
  });

  int get subtotal => (unitPrice * quantity).round();
}

class ParkedTicket {
  final String id;
  final Customer? customer;
  final List<CartItemModel> cart;
  final DateTime createdAt;

  ParkedTicket({
    required this.id,
    required this.customer,
    required this.cart,
    required this.createdAt,
  });
}

class DesktopPosScreen extends StatefulWidget {
  const DesktopPosScreen({super.key});

  @override
  State<DesktopPosScreen> createState() => _DesktopPosScreenState();
}

class _DesktopPosScreenState extends State<DesktopPosScreen> {
  final TransactionRepository _transactionRepo = TransactionRepository();
  final OrderRepository _orderRepo = OrderRepository();
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  // Search & Focus Nodes for Desktop Keyboard Hotkeys
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final TextEditingController _cashTenderedController = TextEditingController();
  final FocusNode _cashFocusNode = FocusNode();

  List<TransactionModel> _allProducts = [];
  List<TransactionModel> _filteredProducts = [];
  String _selectedCategory = 'Semua';
  bool _isLoading = true;
  bool _isSubmitting = false;

  // Customers
  List<Customer> _allCustomers = [];
  Customer? _selectedCustomer;

  // Cart & Hold / Park Orders
  final List<CartItemModel> _cart = [];
  final List<ParkedTicket> _parkedTickets = [];
  int _cashTendered = 0;
  String _selectedPerfumeDefault = 'Akasia';

  final List<String> _perfumeOptions = [
    'Akasia',
    'Lavender',
    'Ocean Fresh',
    'Snappy',
    'Sakura',
    'Vanilla',
    'Tanpa Parfum'
  ];

  @override
  void initState() {
    super.initState();
    _loadInitialData();
    _searchController.addListener(_filterProducts);
  }

  @override
  void dispose() {
    _searchController.removeListener(_filterProducts);
    _searchController.dispose();
    _searchFocusNode.dispose();
    _cashTenderedController.dispose();
    _cashFocusNode.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    setState(() => _isLoading = true);
    try {
      final products = await _transactionRepo.getAllTransactions();
      final customerData = await _dbHelper.getAllCustomers();
      final customers = customerData.map((e) => Customer.fromMap(e)).toList();

      if (mounted) {
        setState(() {
          _allProducts = products;
          _allCustomers = customers;
          _filterProducts();
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memuat katalog POS: $e')),
        );
      }
    }
  }

  void _filterProducts() {
    final query = _searchController.text.trim().toLowerCase();
    setState(() {
      _filteredProducts = _allProducts.where((product) {
        final matchesQuery = product.nama.toLowerCase().contains(query) ||
            (product.barcode != null && product.barcode!.toLowerCase().contains(query));

        if (!matchesQuery) return false;

        if (_selectedCategory == 'Semua') return true;
        if (_selectedCategory == 'Cuci Kiloan') {
          return product.type == TransactionType.item && product.unit == 'kg';
        }
        if (_selectedCategory == 'Cuci Satuan') {
          return product.type == TransactionType.item && product.unit == 'pcs';
        }
        if (_selectedCategory == 'Gosok / Setrika') {
          return product.type == TransactionType.iron;
        }
        if (_selectedCategory == 'Produk Retail') {
          return product.type == TransactionType.item && product.machineType == null && product.unit == 'pcs';
        }
        return true;
      }).toList();
    });
  }

  int _calculateTotal() {
    return _cart.fold(0, (sum, item) => sum + item.subtotal);
  }

  double _calculateTotalWeight() {
    return _cart
        .where((item) => item.unit == 'kg')
        .fold(0.0, (sum, item) => sum + item.quantity);
  }

  int _calculateTotalPcs() {
    return _cart
        .where((item) => item.unit != 'kg')
        .fold(0, (sum, item) => sum + item.quantity.toInt());
  }

  // --- Cart Management ---
  void _addToCart(TransactionModel product) {
    final existingIndex = _cart.indexWhere((item) => item.product.id == product.id);

    if (existingIndex >= 0) {
      final current = _cart[existingIndex];
      if (!product.isUnlimitedStock && (product.stock ?? 0) <= current.quantity) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Stok "${product.nama}" tidak mencukupi!')),
        );
        return;
      }
      setState(() {
        current.quantity += (current.unit == 'kg' ? 0.5 : 1.0);
      });
    } else {
      if (!product.isUnlimitedStock && (product.stock ?? 0) <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Stok "${product.nama}" habis!')),
        );
        return;
      }

      if (product.unit == 'kg') {
        _promptWeightDialog(product);
      } else {
        setState(() {
          _cart.add(
            CartItemModel(
              product: product,
              quantity: 1.0,
              unit: product.unit,
              unitPrice: product.harga,
              perfume: _selectedPerfumeDefault,
            ),
          );
        });
      }
    }
  }

  Future<void> _promptWeightDialog(TransactionModel product, [CartItemModel? existingItem]) async {
    final controller = TextEditingController(
      text: existingItem != null ? existingItem.quantity.toString() : '3.0',
    );

    final double? weight = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.scale_rounded, color: AppColors.primary),
            const SizedBox(width: 8),
            Expanded(child: Text('Timbang ${product.nama}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tarif: ${formatRp(product.harga)} / kg', style: const TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              autofocus: true,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: AppColors.primary),
              textAlign: TextAlign.center,
              decoration: InputDecoration(
                labelText: 'Berat Pakaian (Kg)',
                suffixText: 'kg',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.primary, width: 2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text('Preset Cepat:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [1.0, 2.0, 3.0, 4.0, 5.0, 7.0, 10.0].map((preset) {
                return ActionChip(
                  label: Text('${preset.toStringAsFixed(preset.truncateToDouble() == preset ? 0 : 1)} kg'),
                  onPressed: () => controller.text = preset.toString(),
                );
              }).toList(),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () {
              final w = double.tryParse(controller.text.replaceAll(',', '.'));
              if (w == null || w <= 0) {
                ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Masukkan angka berat yang valid')));
                return;
              }
              Navigator.pop(ctx, w);
            },
            child: const Text('Terapkan', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (weight != null && weight > 0) {
      setState(() {
        if (existingItem != null) {
          existingItem.quantity = weight;
        } else {
          final idx = _cart.indexWhere((c) => c.product.id == product.id);
          if (idx >= 0) {
            _cart[idx].quantity = weight;
          } else {
            _cart.add(
              CartItemModel(
                product: product,
                quantity: weight,
                unit: 'kg',
                unitPrice: product.harga,
                perfume: _selectedPerfumeDefault,
              ),
            );
          }
        }
      });
    }
  }

  void _editItemNote(CartItemModel item) async {
    final noteCtrl = TextEditingController(text: item.note ?? '');
    String selectedP = item.perfume ?? _selectedPerfumeDefault;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.edit_note_rounded, color: AppColors.primary),
              const SizedBox(width: 8),
              Expanded(child: Text('Kustomisasi: ${item.product.nama}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Aroma Parfum:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _perfumeOptions.map((p) {
                  final isSelected = selectedP == p;
                  return ChoiceChip(
                    label: Text(p),
                    selected: isSelected,
                    selectedColor: AppColors.primary.withValues(alpha: 0.15),
                    labelStyle: TextStyle(
                      color: isSelected ? AppColors.primary : AppColors.textPrimary,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                    ),
                    onSelected: (selected) {
                      if (selected) {
                        setModalState(() => selectedP = p);
                      }
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              const Text('Catatan Pakaian Khusus:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
              const SizedBox(height: 8),
              TextField(
                controller: noteCtrl,
                decoration: InputDecoration(
                  hintText: 'Contoh: Pakaian luntur / Jangan disetrika terlalu panas / Kancing lepas...',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  contentPadding: const EdgeInsets.all(12),
                ),
                maxLines: 2,
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
              onPressed: () {
                setState(() {
                  item.note = noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim();
                  item.perfume = selectedP;
                });
                Navigator.pop(ctx);
              },
              child: const Text('Simpan', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  // --- Hold / Park & Recall Queue ---
  void _parkCurrentTicket() {
    if (_cart.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Keranjang masih kosong, tidak ada order untuk ditahan')),
      );
      return;
    }

    final ticketId = 'TKT-${_parkedTickets.length + 1}';
    final parked = ParkedTicket(
      id: ticketId,
      customer: _selectedCustomer,
      cart: List.from(_cart),
      createdAt: DateTime.now(),
    );

    setState(() {
      _parkedTickets.add(parked);
      _cart.clear();
      _selectedCustomer = null;
      _cashTendered = 0;
      _cashTenderedController.clear();
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.warning,
        content: Text('Order berhasil ditahan di slot $ticketId! Siap untuk pelanggan berikutnya.'),
      ),
    );
  }

  void _recallParkedTicket(ParkedTicket ticket) {
    if (_cart.isNotEmpty) {
      _parkCurrentTicket();
    }

    setState(() {
      _cart.clear();
      _cart.addAll(ticket.cart);
      _selectedCustomer = ticket.customer;
      _parkedTickets.remove(ticket);
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.success,
        content: Text('Order ${ticket.id} (${ticket.customer?.name ?? "Pelanggan Umum"}) berhasil dipanggil kembali.'),
      ),
    );
  }

  // --- Customer Selection & Quick Add ---
  Future<void> _openCustomerSelector() async {
    final searchCtrl = TextEditingController();
    List<Customer> filtered = List.from(_allCustomers);

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Container(
            width: 580,
            height: 540,
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.people_alt_rounded, color: AppColors.primary),
                        SizedBox(width: 8),
                        Text('Pilih Pelanggan (F2)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.person_add_rounded, color: AppColors.primary),
                      tooltip: 'Tambah Pelanggan Baru',
                      onPressed: () async {
                        final newCust = await _quickAddCustomerDialog();
                        if (newCust != null) {
                          await _loadInitialData();
                          setState(() => _selectedCustomer = newCust);
                          if (ctx.mounted) Navigator.pop(ctx);
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: searchCtrl,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: 'Ketik nama atau No. WhatsApp...',
                    prefixIcon: const Icon(Icons.search, color: AppColors.primary),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  ),
                  onChanged: (val) {
                    setModalState(() {
                      filtered = _allCustomers
                          .where((c) =>
                              c.name.toLowerCase().contains(val.toLowerCase()) ||
                              c.phone.contains(val))
                          .toList();
                    });
                  },
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.person_off_rounded, size: 48, color: Colors.grey.shade400),
                              const SizedBox(height: 8),
                              const Text('Pelanggan tidak ditemukan', style: TextStyle(color: AppColors.textSecondary)),
                            ],
                          ),
                        )
                      : ListView.separated(
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) => const Divider(height: 1, color: AppColors.border),
                          itemBuilder: (context, index) {
                            final c = filtered[index];
                            final isSelected = _selectedCustomer?.id == c.id;
                            return ListTile(
                              leading: CircleAvatar(
                                backgroundColor: isSelected ? AppColors.primary : AppColors.surfaceAlt,
                                foregroundColor: isSelected ? Colors.white : AppColors.textPrimary,
                                child: Text(c.name.isNotEmpty ? c.name[0].toUpperCase() : '?'),
                              ),
                              title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                              subtitle: Text(c.phone, style: const TextStyle(color: AppColors.textSecondary)),
                              trailing: isSelected ? const Icon(Icons.check_circle, color: AppColors.primary) : null,
                              onTap: () {
                                setState(() => _selectedCustomer = c);
                                Navigator.pop(ctx);
                              },
                            );
                          },
                        ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          setState(() => _selectedCustomer = null);
                          Navigator.pop(ctx);
                        },
                        child: const Text('Pelanggan Umum (Tanpa Nama)'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Tutup', style: TextStyle(color: Colors.white)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<Customer?> _quickAddCustomerDialog() async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();

    return showDialog<Customer>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Tambah Pelanggan Baru'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Nama Lengkap',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: 'No. WhatsApp / HP',
                hintText: '08123456789',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            onPressed: () async {
              final name = nameCtrl.text.trim();
              var phone = phoneCtrl.text.trim();
              if (name.isEmpty || phone.isEmpty) {
                ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Nama dan No HP wajib diisi')));
                return;
              }
              if (phone.startsWith('08')) {
                phone = '+628${phone.substring(2)}';
              } else if (phone.startsWith('628')) {
                phone = '+$phone';
              }

              final newId = await _dbHelper.insertCustomer({
                'name': name,
                'phone': phone,
                'address': '',
                'created_at': DateTime.now().toIso8601String(),
              });

              final created = Customer(id: newId, name: name, phone: phone, address: '', createdAt: DateTime.now());
              if (ctx.mounted) Navigator.pop(ctx, created);
            },
            child: const Text('Simpan Pelanggan', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  // --- Order Submission Engine ---
  Future<void> _submitOrder(String paymentMode) async {
    if (_isSubmitting) return;
    if (_cart.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Keranjang belanja masih kosong!')));
      return;
    }

    final total = _calculateTotal();
    final customerName = _selectedCustomer?.name ?? 'Pelanggan Umum';
    final customerPhone = _selectedCustomer?.phone ?? '';

    // Validate stocks
    for (var item in _cart) {
      if (!item.product.isUnlimitedStock) {
        if ((item.product.stock ?? 0) < item.quantity) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Stok ${item.product.nama} tidak cukup (Tersedia: ${item.product.stock})')),
          );
          return;
        }
      }
    }

    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getInt('user_id') ?? 1;

    // Convert CartItems to OrderItems
    final orderItems = _cart.map((c) {
      final itemNoteCombined = [
        if (c.perfume != null && c.perfume!.isNotEmpty) 'Parfum: ${c.perfume}',
        if (c.note != null && c.note!.isNotEmpty) c.note,
      ].join(' | ');

      return OrderItem(
        itemId: c.product.id ?? 0,
        itemName: c.product.nama,
        quantity: c.quantity.toInt() > 0 ? c.quantity.toInt() : 1,
        quantityDecimal: c.quantity,
        weight: c.unit == 'kg' ? c.quantity : 0.0,
        unit: c.unit,
        unitPrice: c.unitPrice,
        price: c.subtotal,
        note: itemNoteCombined.isNotEmpty ? itemNoteCombined : null,
        machineType: c.product.machineType,
      );
    }).toList();

    setState(() => _isSubmitting = true);

    try {
      if (paymentMode == 'belum_bayar') {
        final orderId = await _orderRepo.createOrder(
          customerName,
          orderItems,
          total,
          userId,
          customerPhone: customerPhone,
          isPaid: false,
          paidAmount: 0,
          paymentMethod: 'none',
        );

        if (orderId != null) {
          await _deductStocks();
          final order = await _orderRepo.getOrder(orderId);
          _clearCart();
          if (mounted && order != null) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ReceiptScreen(order: order, isPaid: false, paymentMethod: 'none', paidAmount: 0),
              ),
            );
          }
        }
      } else if (paymentMode == 'lunas') {
        final orderId = await _orderRepo.createOrder(
          customerName,
          orderItems,
          total,
          userId,
          customerPhone: customerPhone,
          isPaid: true,
          paidAmount: total,
          cashTendered: _cashTendered > total ? _cashTendered : total,
          changeAmount: _cashTendered > total ? (_cashTendered - total) : 0,
          paymentMethod: 'cash',
        );

        if (orderId != null) {
          final initialOrder = await _orderRepo.getOrder(orderId);
          if (initialOrder != null && mounted) {
            final paymentSuccess = await Navigator.push<bool>(
              context,
              MaterialPageRoute(
                builder: (_) => PaymentScreen(order: initialOrder),
              ),
            );

            if (paymentSuccess == true) {
              await _deductStocks();
              _clearCart();
              if (mounted) {
                final updated = await _orderRepo.getOrder(orderId);
                if (updated != null) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ReceiptScreen(
                        order: updated,
                        isPaid: true,
                        paymentMethod: updated.paymentMethod,
                        paidAmount: total,
                      ),
                    ),
                  );
                }
              }
            } else {
              await _orderRepo.deleteOrder(orderId);
            }
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error order: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _deductStocks() async {
    for (var item in _cart) {
      if (!item.product.isUnlimitedStock && item.product.id != null) {
        await _transactionRepo.decreaseStock(item.product.id!, item.quantity.toInt());
      }
    }
  }

  void _clearCart() {
    setState(() {
      _cart.clear();
      _selectedCustomer = null;
      _cashTendered = 0;
      _cashTenderedController.clear();
    });
  }

  // --- Keyboard Shortcuts Interceptor ---
  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    if (event.logicalKey == LogicalKeyboardKey.f1) {
      _submitOrder('lunas');
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.f2) {
      _openCustomerSelector();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.f8) {
      _parkCurrentTicket();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.f12) {
      _clearCart();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.space) {
      if (!_searchFocusNode.hasFocus) {
        final total = _calculateTotal();
        setState(() {
          _cashTendered = total;
          _cashTenderedController.text = total.toString();
        });
        return KeyEventResult.handled;
      }
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final total = _calculateTotal();
    final totalWeight = _calculateTotalWeight();
    final totalPcs = _calculateTotalPcs();
    final change = _cashTendered > total ? (_cashTendered - total) : 0;

    return Focus(
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : Row(
                children: [
                  // =========================================================
                  // KOLOM 1: KATEGORI & FILTER CEPAT (20% Width)
                  // =========================================================
                  Container(
                    width: 220,
                    decoration: const BoxDecoration(
                      color: AppColors.surface,
                      border: Border(right: BorderSide(color: AppColors.border)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Search Box
                        Padding(
                          padding: const EdgeInsets.all(12.0),
                          child: TextField(
                            controller: _searchController,
                            focusNode: _searchFocusNode,
                            decoration: InputDecoration(
                              hintText: 'Cari layanan (F1)...',
                              prefixIcon: const Icon(Icons.search, size: 18, color: AppColors.primary),
                              isDense: true,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                            ),
                          ),
                        ),
                        const Divider(height: 1, color: AppColors.border),

                        const Padding(
                          padding: EdgeInsets.fromLTRB(16, 12, 16, 6),
                          child: Text('KATEGORI LAYANAN', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textMuted)),
                        ),

                        _buildCategoryTile('Semua', Icons.grid_view_rounded, _allProducts.length),
                        _buildCategoryTile('Cuci Kiloan', Icons.local_laundry_service_rounded, _allProducts.where((p) => p.unit == 'kg').length),
                        _buildCategoryTile('Cuci Satuan', Icons.checkroom_rounded, _allProducts.where((p) => p.unit == 'pcs' && p.type == TransactionType.item).length),
                        _buildCategoryTile('Gosok / Setrika', Icons.iron_rounded, _allProducts.where((p) => p.type == TransactionType.iron).length),
                        _buildCategoryTile('Produk Retail', Icons.shopping_basket_rounded, _allProducts.where((p) => p.machineType == null && p.unit == 'pcs').length),

                        const Spacer(),

                        // Parked Orders Bar
                        if (_parkedTickets.isNotEmpty)
                          Container(
                            margin: const EdgeInsets.all(12),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.warning.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.warning.withValues(alpha: 0.3)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text('Order Ditahan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.warningDark)),
                                    Badge(label: Text('${_parkedTickets.length}')),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                ..._parkedTickets.map((ticket) {
                                  return InkWell(
                                    onTap: () => _recallParkedTicket(ticket),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 4),
                                      child: Row(
                                        children: [
                                          const Icon(Icons.restore_page_rounded, size: 14, color: AppColors.warningDark),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              '${ticket.id} (${ticket.customer?.name ?? "Umum"})',
                                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),

                  // =========================================================
                  // KOLOM 2: KATALOG PRODUK & LAYANAN (45% Width)
                  // =========================================================
                  Expanded(
                    flex: 5,
                    child: Container(
                      color: AppColors.background,
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Katalog: $_selectedCategory (${_filteredProducts.length} Item)',
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                              ),
                              Row(
                                children: [
                                  if (_selectedCategory == 'Cuci Kiloan')
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: AppColors.infoBg,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: AppColors.info.withValues(alpha: 0.3)),
                                      ),
                                      child: const Text('Tarif per Kg • Timbangan Otomatis', style: TextStyle(fontSize: 11, color: AppColors.infoDark, fontWeight: FontWeight.bold)),
                                    ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          Expanded(
                            child: _filteredProducts.isEmpty
                                ? Center(
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.inventory_2_outlined, size: 54, color: Colors.grey.shade400),
                                        const SizedBox(height: 12),
                                        const Text('Tidak ada layanan/produk yang cocok', style: TextStyle(color: AppColors.textSecondary)),
                                      ],
                                    ),
                                  )
                                : GridView.builder(
                                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                                      maxCrossAxisExtent: 220,
                                      childAspectRatio: 1.25,
                                      crossAxisSpacing: 12,
                                      mainAxisSpacing: 12,
                                    ),
                                    itemCount: _filteredProducts.length,
                                    itemBuilder: (context, index) {
                                      final product = _filteredProducts[index];
                                      return _buildProductCard(product);
                                    },
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // =========================================================
                  // KOLOM 3: STICKY LIVE CART & CHECKOUT WORKSTATION (35%)
                  // =========================================================
                  Container(
                    width: 380,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      border: const Border(left: BorderSide(color: AppColors.border)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.03),
                          blurRadius: 10,
                          offset: const Offset(-2, 0),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        // Customer Profile Card
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: const BoxDecoration(
                            color: AppColors.surfaceAlt,
                            border: Border(bottom: BorderSide(color: AppColors.border)),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor: _selectedCustomer != null ? AppColors.primary : Colors.grey.shade300,
                                child: Icon(
                                  _selectedCustomer != null ? Icons.person : Icons.person_outline,
                                  color: _selectedCustomer != null ? Colors.white : Colors.grey.shade700,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _selectedCustomer?.name ?? 'Pelanggan Umum',
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.textPrimary),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      _selectedCustomer?.phone.isNotEmpty == true ? _selectedCustomer!.phone : 'Belum pilih pelanggan',
                                      style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                                    ),
                                  ],
                                ),
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                                  foregroundColor: AppColors.primary,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                                onPressed: _openCustomerSelector,
                                child: const Text('Pilih (F2)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                        ),

                        // Ticket Header
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.receipt_long_rounded, size: 18, color: AppColors.textPrimary),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Keranjang (${_cart.length} Item)',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.textPrimary),
                                  ),
                                ],
                              ),
                              Row(
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.pause_circle_outline_rounded, size: 18, color: AppColors.warningDark),
                                    tooltip: 'Tahan Order (F8)',
                                    onPressed: _parkCurrentTicket,
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_sweep_outlined, size: 18, color: AppColors.danger),
                                    tooltip: 'Kosongkan Keranjang (F12)',
                                    onPressed: _clearCart,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1, color: AppColors.border),

                        // Cart Items List
                        Expanded(
                          child: _cart.isEmpty
                              ? Center(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.shopping_cart_outlined, size: 48, color: Colors.grey.shade300),
                                      const SizedBox(height: 8),
                                      const Text('Keranjang masih kosong', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                                      const SizedBox(height: 4),
                                      const Text('Pilih layanan di samping untuk memulai', style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
                                    ],
                                  ),
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  itemCount: _cart.length,
                                  separatorBuilder: (_, __) => const Divider(height: 8, color: AppColors.border),
                                  itemBuilder: (context, index) {
                                    final item = _cart[index];
                                    return _buildCartItemTile(item);
                                  },
                                ),
                        ),

                        // Cart Calculation & Tender Workspace
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: const BoxDecoration(
                            color: AppColors.surface,
                            border: Border(top: BorderSide(color: AppColors.border)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Breakdown
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Total Muatan: ${totalWeight > 0 ? "${totalWeight.toStringAsFixed(1)} kg" : ""}${totalWeight > 0 && totalPcs > 0 ? " + " : ""}${totalPcs > 0 ? "$totalPcs pcs" : ""}',
                                    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                                  ),
                                  Text('Subtotal: ${formatRp(total)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                                ],
                              ),
                              const SizedBox(height: 8),

                              // Big Total Display
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: AppColors.primaryBg,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text('TOTAL TAGIHAN:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.primaryDark)),
                                    Text(
                                      formatRp(total),
                                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.primary, letterSpacing: -0.5),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),

                              // Quick Cash Buttons
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(vertical: 8),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          _cashTendered = total;
                                          _cashTenderedController.text = total.toString();
                                        });
                                      },
                                      child: const Text('Pas (Space)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(vertical: 8),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          _cashTendered = 50000;
                                          _cashTenderedController.text = '50000';
                                        });
                                      },
                                      child: const Text('50k', style: TextStyle(fontSize: 11)),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(vertical: 8),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          _cashTendered = 100000;
                                          _cashTenderedController.text = '100000';
                                        });
                                      },
                                      child: const Text('100k', style: TextStyle(fontSize: 11)),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),

                              // Cash Input & Change
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _cashTenderedController,
                                      focusNode: _cashFocusNode,
                                      keyboardType: TextInputType.number,
                                      decoration: InputDecoration(
                                        labelText: 'Uang Diterima',
                                        prefixText: 'Rp ',
                                        isDense: true,
                                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                      ),
                                      onChanged: (val) {
                                        final num = int.tryParse(val.replaceAll('.', '').replaceAll(',', '')) ?? 0;
                                        setState(() => _cashTendered = num);
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      const Text('Kembalian:', style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
                                      Text(
                                        formatRp(change),
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                          color: change > 0 ? AppColors.successDark : AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),

                              // Execution Buttons
                              Row(
                                children: [
                                  Expanded(
                                    flex: 2,
                                    child: ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.primary,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(vertical: 14),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                      onPressed: _isSubmitting ? null : () => _submitOrder('lunas'),
                                      icon: _isSubmitting
                                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                          : const Icon(Icons.print_rounded, size: 18),
                                      label: const Text('Bayar Lunas (F1)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(vertical: 14),
                                        foregroundColor: AppColors.warningDark,
                                        side: const BorderSide(color: AppColors.warning),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                      onPressed: _isSubmitting ? null : () => _submitOrder('belum_bayar'),
                                      child: const Text('Simpan Nota', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildCategoryTile(String title, IconData icon, int count) {
    final isSelected = _selectedCategory == title;
    return ListTile(
      dense: true,
      selected: isSelected,
      selectedTileColor: AppColors.primary.withValues(alpha: 0.1),
      leading: Icon(icon, size: 20, color: isSelected ? AppColors.primary : AppColors.textSecondary),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          color: isSelected ? AppColors.primary : AppColors.textPrimary,
        ),
      ),
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary.withValues(alpha: 0.15) : AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          '$count',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: isSelected ? AppColors.primary : AppColors.textSecondary,
          ),
        ),
      ),
      onTap: () {
        setState(() {
          _selectedCategory = title;
          _filterProducts();
        });
      },
    );
  }

  Widget _buildProductCard(TransactionModel product) {
    final isKg = product.unit == 'kg';
    final hasStockLimit = !product.isUnlimitedStock;
    final stock = product.stock ?? 0;
    final isOutOfStock = hasStockLimit && stock <= 0;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: isOutOfStock ? null : () => _addToCart(product),
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: isKg ? AppColors.infoBg : AppColors.secondaryBg,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      isKg ? 'KILOAN' : 'SATUAN',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: isKg ? AppColors.infoDark : AppColors.secondaryDark,
                      ),
                    ),
                  ),
                  if (hasStockLimit)
                    Text(
                      'Stok: $stock',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: isOutOfStock ? AppColors.danger : AppColors.textSecondary,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Text(
                  product.nama,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.textPrimary),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${formatRp(product.harga)} / ${product.unit}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary),
                  ),
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.add, size: 16, color: AppColors.primary),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCartItemTile(CartItemModel item) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.product.nama,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.textPrimary),
                    ),
                    Text(
                      '${formatRp(item.unitPrice)} / ${item.unit}',
                      style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              Text(
                formatRp(item.subtotal),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.primary),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              // Modifiers Button
              InkWell(
                onTap: () => _editItemNote(item),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.tune_rounded, size: 12, color: AppColors.primary),
                      const SizedBox(width: 4),
                      Text(
                        item.perfume ?? 'Parfum',
                        style: const TextStyle(fontSize: 10, color: AppColors.textPrimary),
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),

              // Quantity Controls
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                icon: const Icon(Icons.remove_circle_outline, size: 18, color: AppColors.textSecondary),
                onPressed: () {
                  setState(() {
                    if (item.unit == 'kg') {
                      if (item.quantity > 0.5) {
                        item.quantity -= 0.5;
                      } else {
                        _cart.remove(item);
                      }
                    } else {
                      if (item.quantity > 1) {
                        item.quantity -= 1;
                      } else {
                        _cart.remove(item);
                      }
                    }
                  });
                },
              ),
              InkWell(
                onTap: item.unit == 'kg' ? () => _promptWeightDialog(item.product, item) : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    '${item.quantity.toStringAsFixed(item.unit == 'kg' ? 1 : 0)} ${item.unit}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
              ),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                icon: const Icon(Icons.add_circle_outline, size: 18, color: AppColors.primary),
                onPressed: () {
                  setState(() {
                    if (item.unit == 'kg') {
                      item.quantity += 0.5;
                    } else {
                      item.quantity += 1;
                    }
                  });
                },
              ),
            ],
          ),
          if (item.note != null && item.note!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Catatan: ${item.note}',
                style: const TextStyle(fontSize: 10, fontStyle: FontStyle.italic, color: AppColors.textSecondary),
              ),
            ),
        ],
      ),
    );
  }
}
