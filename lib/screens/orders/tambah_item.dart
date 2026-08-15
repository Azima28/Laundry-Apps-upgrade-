import 'package:flutter/material.dart';
import '../../transactions/transaction_repository.dart';
import '../../database/models/transaction_model.dart';
import '../../utils/currency_format.dart';

class TambahItemScreen extends StatefulWidget {
  @override
  _TambahItemScreenState createState() => _TambahItemScreenState();
}

class _TambahItemScreenState extends State<TambahItemScreen> {
  final TextEditingController _namaController = TextEditingController();
  final TextEditingController _hargaController = TextEditingController();
  final TextEditingController _stockController = TextEditingController();
  final TransactionRepository _repository = TransactionRepository();
  List<TransactionModel> _items = [];
  bool _isUnlimitedStock = false;
  bool _isStaffRestockable = false;
  // machine fields
  String? _machineType; // 'cuci' or 'pengering' or null
  int? _machineId; // 1 == 0001 (cuci), 2 == 0002 (pengering)

  @override
  void initState() {
    super.initState();
    _loadItems();
    _namaController.addListener(_autoDetectMachineType);
  }

  void _autoDetectMachineType() {
    final name = _namaController.text.toLowerCase();
    if (name.contains('kering') || name.contains('pengering') || name.contains('dryer') || name.contains('jemur')) {
      if (_machineType != 'pengering') {
        setState(() { _machineType = 'pengering'; _machineId = 2; });
      }
    } else if (name.contains('cuci') || name.contains('wash') || name.contains('basah')) {
      if (_machineType != 'cuci') {
        setState(() { _machineType = 'cuci'; _machineId = 1; });
      }
    }
  }

  @override
  void dispose() {
    _namaController.dispose();
    _hargaController.dispose();
    _stockController.dispose();
    super.dispose();
  }

  Future<void> _loadItems() async {
    final items = await _repository.getAllTransactions();
    setState(() {
      _items = items;
    });
  }

  Future<void> _tambahItem() async {
    final String nama = _namaController.text.trim();
    final String hargaText = _hargaController.text.trim();
    final String stockText = _stockController.text.trim();
    
    if (nama.isEmpty || hargaText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Nama dan harga harus diisi')),
      );
      return;
    }

    final int? harga = int.tryParse(hargaText);
    if (harga == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Harga harus berupa angka')),
      );
      return;
    }

    int? stock;
    if (!_isUnlimitedStock) {
      stock = int.tryParse(stockText);
      if (stock == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Stok harus berupa angka')),
        );
        return;
      }
    }

    final item = TransactionModel(
      nama: nama,
      harga: harga,
      stock: stock,
      isUnlimitedStock: _isUnlimitedStock,
      isStaffRestockable: _isStaffRestockable,
      machineType: _machineType,
      machineId: _machineId,
      type: TransactionType.item,
      createdAt: DateTime.now(),
    );
    
    final success = await _repository.insertTransaction(item);
    
    if (success > 0) {
      _namaController.clear();
      _hargaController.clear();
      _stockController.clear();
      setState(() {
        _isUnlimitedStock = false;
        _isStaffRestockable = false;
        _machineType = null;
        _machineId = null;
      });
      _loadItems();
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Item berhasil ditambahkan')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menambahkan item')),
      );
    }
  }

  Future<void> _toggleStaffRestockable(TransactionModel item) async {
    final success = await _repository.updateTransaction(
      item.copyWith(isStaffRestockable: !item.isStaffRestockable),
    );
    if (success) {
      _loadItems();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Akses restock staff "${item.nama}" diperbarui')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memperbarui akses restock staff')),
      );
    }
  }

  Future<void> _updateStock(TransactionModel item) async {
    TextEditingController stockUpdateController = TextEditingController();
    bool? result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Update Stok ${item.nama}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Stok saat ini: ${item.isUnlimitedStock ? "Unlimited" : item.stock}'),
            SizedBox(height: 16),
            if (!item.isUnlimitedStock) TextField(
              controller: stockUpdateController,
              decoration: InputDecoration(
                labelText: 'Jumlah perubahan stok',
                hintText: '+5 untuk tambah, -3 untuk kurangi',
              ),
              keyboardType: TextInputType.numberWithOptions(signed: true),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('Update'),
          ),
        ],
      ),
    );

    if (result == true && !item.isUnlimitedStock) {
      int? change = int.tryParse(stockUpdateController.text);
      if (change != null) {
        int newStock = (item.stock ?? 0) + change;
        if (newStock < 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Stok tidak boleh kurang dari 0')),
          );
          return;
        }
        
        final success = await _repository.updateTransaction(
          item.copyWith(stock: newStock),
        );
        
        if (success) {
          _loadItems();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Stok berhasil diupdate')),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Gagal mengupdate stok')),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Tambah Item', style: TextStyle(color: Colors.white)), backgroundColor: Colors.indigo),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            TextField(
              controller: _namaController,
              decoration: InputDecoration(
                labelText: 'Nama Item',
                border: OutlineInputBorder(),
              ),
            ),
            SizedBox(height: 16),
            TextField(
              controller: _hargaController,
              decoration: InputDecoration(
                labelText: 'Harga',
                border: OutlineInputBorder(),
                prefixText: 'Rp ',
              ),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 12),
            // Machine type selector (visual cards)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Tipe Mesin (opsional)', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() { _machineType = 'cuci'; _machineId = 1; }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
                          decoration: BoxDecoration(
                            color: _machineType == 'cuci' ? Colors.indigo.shade50 : Colors.white,
                            border: Border.all(color: _machineType == 'cuci' ? Colors.indigo : Colors.grey.shade300),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            children: [
                              Icon(Icons.local_laundry_service, color: _machineType == 'cuci' ? Colors.indigo : Colors.grey),
                              const SizedBox(height: 6),
                              Text('Mesin Cuci', style: TextStyle(fontWeight: FontWeight.w600, color: _machineType == 'cuci' ? Colors.indigo : Colors.black)),
                              if (_machineType == 'cuci') Text('ID 0001', style: TextStyle(fontSize: 12, color: Colors.grey[700])),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() { _machineType = 'pengering'; _machineId = 2; }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
                          decoration: BoxDecoration(
                            color: _machineType == 'pengering' ? Colors.orange.shade50 : Colors.white,
                            border: Border.all(color: _machineType == 'pengering' ? Colors.orange : Colors.grey.shade300),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            children: [
                              Icon(Icons.wb_sunny_rounded, color: _machineType == 'pengering' ? Colors.orange : Colors.grey),
                              const SizedBox(height: 6),
                              Text('Pengering', style: TextStyle(fontWeight: FontWeight.w600, color: _machineType == 'pengering' ? Colors.orange : Colors.black)),
                              if (_machineType == 'pengering') Text('ID 0002', style: TextStyle(fontSize: 12, color: Colors.grey[700])),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: Icon(Icons.clear, color: _machineType == null ? Colors.grey : Colors.red),
                      tooltip: 'Tidak Ada',
                      onPressed: () => setState(() { _machineType = null; _machineId = null; }),
                    ),
                  ],
                ),
              ],
            ),
            SizedBox(height: 16),
            Row(
              children: [
                Checkbox(
                  value: _isUnlimitedStock,
                  onChanged: (value) {
                    setState(() {
                      _isUnlimitedStock = value ?? false;
                      if (_isUnlimitedStock) {
                        _stockController.clear();
                        _isStaffRestockable = false;
                      }
                    });
                  },
                ),
                Text('Stok Unlimited'),
                if (!_isUnlimitedStock) ...[
                  const SizedBox(width: 16),
                  Checkbox(
                    value: _isStaffRestockable,
                    onChanged: (value) {
                      setState(() {
                        _isStaffRestockable = value ?? false;
                      });
                    },
                  ),
                  const Text('Izinkan Staff Restock'),
                ],
              ],
            ),
            if (!_isUnlimitedStock) ...[
              SizedBox(height: 16),
              TextField(
                controller: _stockController,
                decoration: InputDecoration(
                  labelText: 'Jumlah Stok',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.number,
              ),
            ],
            SizedBox(height: 16),
            SizedBox(height: 16),
            ElevatedButton(
              onPressed: _tambahItem,
              style: ElevatedButton.styleFrom(
                minimumSize: Size(double.infinity, 50),
                backgroundColor: Colors.indigo,
              ),
              child: Text('Tambah Item', style: TextStyle(fontSize: 16, color: Colors.white)),
            ),
            SizedBox(height: 16),
            Expanded(
              flex: 3,
              child: Builder(builder: (context) {
                final visibleItems = _items.where((item) => item.type == TransactionType.item).toList();
                return ListView.builder(
                  itemCount: visibleItems.length,
                  itemBuilder: (context, index) {
                    final item = visibleItems[index];
                  
                    return Card(
                      margin: EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                      child: ListTile(
                        title: Text(item.nama),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Harga: ${formatRp(item.harga)}'),
                            Row(
                              children: [
                                Text(
                                  'Stok: ${item.isUnlimitedStock ? "Unlimited" : (item.stock ?? 0)}',
                                  style: TextStyle(
                                    color: item.isUnlimitedStock || (item.stock ?? 0) > 0
                                      ? Colors.green
                                      : Colors.red,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                if (!item.isUnlimitedStock && item.isStaffRestockable) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.orange.shade50,
                                      border: Border.all(color: Colors.orange.shade300),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      'Staff Restockable',
                                      style: TextStyle(fontSize: 10, color: Colors.orange.shade800, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            if (item.machineType != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 6.0),
                                child: Text("Tipe mesin: ${item.machineType} ${item.machineId != null ? '(ID ${item.machineId.toString().padLeft(4, '0')})' : ''}"),
                              ),
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!item.isUnlimitedStock) ...[
                              IconButton(
                                icon: Icon(
                                  item.isStaffRestockable ? Icons.verified_user : Icons.gpp_maybe,
                                  color: item.isStaffRestockable ? Colors.orange : Colors.grey,
                                ),
                                tooltip: item.isStaffRestockable ? 'Nonaktifkan Restock Staff' : 'Izinkan Restock Staff',
                                onPressed: () => _toggleStaffRestockable(item),
                              ),
                              IconButton(
                                icon: Icon(Icons.inventory, color: Colors.indigo),
                                onPressed: () => _updateStock(item),
                              ),
                            ],
                            IconButton(
                              icon: Icon(Icons.delete, color: Colors.red),
                              onPressed: () async {
                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (context) => AlertDialog(
                                    title: Text('Hapus Item'),
                                    content: Text('Apakah Anda yakin ingin menghapus "${item.nama}"?'),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.of(context).pop(false),
                                        child: Text('Batal'),
                                      ),
                                      TextButton(
                                        onPressed: () => Navigator.of(context).pop(true),
                                        child: Text('Hapus', style: TextStyle(color: Colors.red)),
                                      ),
                                    ],
                                  ),
                                );
                                
                                if (confirm == true) {
                                  final success = await _repository.deleteTransaction(item.id!);
                                  if (success) {
                                    setState(() {
                                      _items.remove(item);
                                    });
                                    _loadItems();
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Item berhasil dihapus')),
                                    );
                                  } else {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Gagal menghapus item')),
                                    );
                                  }
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}
