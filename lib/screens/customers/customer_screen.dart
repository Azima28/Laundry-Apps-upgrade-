import 'package:flutter/material.dart';
import '../../database/models/database_helper.dart';
import '../../database/models/customer_model.dart';
import 'package:flutter_contacts/flutter_contacts.dart';

class CustomerScreen extends StatefulWidget {
  const CustomerScreen({super.key});

  @override
  State<CustomerScreen> createState() => _CustomerScreenState();
}

class _CustomerScreenState extends State<CustomerScreen> {
  final DatabaseHelper _db = DatabaseHelper.instance;
  List<Customer> _customers = [];
  List<Customer> _filteredCustomers = [];
  bool _isLoading = true;
  final TextEditingController _searchController = TextEditingController();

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

  String _formatPhoneNumber(String phone) {
    // Remove all spaces, dashes, parentheses
    String cleaned = phone.replaceAll(RegExp(r'[\s\-()]+'), '');
    if (cleaned.isEmpty) return '';

    // Standardize format to +62
    if (cleaned.startsWith('+62')) {
      return cleaned;
    } else if (cleaned.startsWith('62')) {
      return '+$cleaned';
    } else if (cleaned.startsWith('0')) {
      return '+62${cleaned.substring(1)}';
    } else {
      return cleaned.startsWith('+') ? cleaned : '+62$cleaned';
    }
  }

  Future<void> _syncContactsFromPhone() async {
    setState(() => _isLoading = true);
    try {
      if (await FlutterContacts.requestPermission()) {
        List<Contact> contacts = await FlutterContacts.getContacts(
          withProperties: true,
          withPhoto: false,
        );

        int newSyncedCount = 0;
        int skippedCount = 0;

        for (var contact in contacts) {
          if (contact.phones.isNotEmpty) {
            String name = contact.displayName;
            String rawPhone = contact.phones.first.number;
            String formattedPhone = _formatPhoneNumber(rawPhone);

            if (formattedPhone.isNotEmpty) {
              bool exists = await _db.checkIfCustomerPhoneExists(formattedPhone);
              if (!exists) {
                await _db.insertCustomer(Customer(
                  name: name,
                  phone: formattedPhone,
                  address: '',
                  createdAt: DateTime.now(),
                ).toMap());
                newSyncedCount++;
              } else {
                skippedCount++;
              }
            }
          }
        }

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Sinkronisasi selesai! Berhasil mengimpor $newSyncedCount pelanggan baru. ($skippedCount sudah ada)'),
              backgroundColor: Colors.green,
            ),
          );
        }
        _loadCustomers();
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Izin akses kontak ditolak. Silakan aktifkan izin kontak di pengaturan HP Anda.'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menyinkronkan kontak: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadCustomers() async {
    setState(() => _isLoading = true);
    final data = await _db.getAllCustomers();
    setState(() {
      _customers = data.map((e) => Customer.fromMap(e)).toList();
      _filteredCustomers = _customers;
      _isLoading = false;
    });
  }

  void _filterCustomers() {
    final query = _searchController.text.toLowerCase();
    setState(() {
      _filteredCustomers = _customers.where((c) {
        return c.name.toLowerCase().contains(query) || 
               c.phone.contains(query);
      }).toList();
    });
  }

  Future<void> _addOrEditCustomer([Customer? customer]) async {
    final nameController = TextEditingController(text: customer?.name);
    
    String initialPhone = customer?.phone ?? '';
    if (initialPhone.startsWith('+62 ')) {
      initialPhone = initialPhone.substring(4);
    } else if (initialPhone.startsWith('+62')) {
      initialPhone = initialPhone.substring(3);
    } else if (initialPhone.startsWith('0')) {
      initialPhone = initialPhone.substring(1);
    }
    final phoneController = TextEditingController(text: initialPhone);
    final addressController = TextEditingController(text: customer?.address);

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) {
        bool saveToPhoneChecked = false;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(customer == null ? 'Tambah Pelanggan' : 'Edit Pelanggan'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(labelText: 'Nama', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: phoneController,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'Nomor WhatsApp (Opsional)', prefixText: '+62 ', border: OutlineInputBorder(), hintText: '812...'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: addressController,
                      maxLines: 2,
                      decoration: const InputDecoration(labelText: 'Alamat (Opsional)', border: OutlineInputBorder()),
                    ),
                    if (customer == null) ...[
                      const SizedBox(height: 8),
                      CheckboxListTile(
                        title: const Text('Simpan juga ke Kontak HP', style: TextStyle(fontSize: 14)),
                        value: saveToPhoneChecked,
                        onChanged: (val) {
                          setDialogState(() {
                            saveToPhoneChecked = val ?? false;
                          });
                        },
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ]
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
                ElevatedButton(
                  onPressed: () {
                    if (nameController.text.trim().isEmpty) {
                      ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Nama wajib diisi')));
                      return;
                    }
                    Navigator.pop(ctx, {
                      'save': true,
                      'saveToPhone': saveToPhoneChecked,
                    });
                  },
                  child: const Text('Simpan'),
                ),
              ],
            );
          }
        );
      },
    );

    if (result != null && result['save'] == true) {
      String finalPhone = phoneController.text.trim();
      if (finalPhone.isNotEmpty) {
        if (finalPhone.startsWith('0')) finalPhone = finalPhone.substring(1);
        finalPhone = '+62$finalPhone';
      }

      if (customer == null) {
        await _db.insertCustomer(Customer(
          name: nameController.text.trim(),
          phone: finalPhone,
          address: addressController.text.trim(),
          createdAt: DateTime.now(),
        ).toMap());
      } else {
        await _db.updateCustomer(customer.copyWith(
          name: nameController.text.trim(),
          phone: finalPhone,
          address: addressController.text.trim(),
        ).toMap());
      }

      bool saveToPhoneSuccess = false;
      if (result['saveToPhone'] == true && finalPhone.isNotEmpty) {
        try {
          if (await FlutterContacts.requestPermission()) {
            final newContact = Contact()
              ..name = Name(first: nameController.text.trim())
              ..phones = [Phone(finalPhone)];
            await newContact.insert();
            saveToPhoneSuccess = true;
          }
        } catch (e) {
          print('Gagal menyimpan ke kontak HP: $e');
        }
      }

      if (mounted) {
        if (saveToPhoneSuccess) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Pelanggan berhasil disimpan di aplikasi dan kontak HP!'),
              backgroundColor: Colors.green,
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Pelanggan berhasil disimpan!'),
              backgroundColor: Colors.green,
            ),
          );
        }
      }
      _loadCustomers();
    }
  }

  Future<void> _deleteCustomer(Customer customer) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Pelanggan?'),
        content: Text('Yakin ingin menghapus ${customer.name}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _db.deleteCustomer(customer.id!);
      _loadCustomers();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: const Text('Data Pelanggan', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.sync_alt, color: Colors.blue),
            tooltip: 'Sinkronkan Kontak HP',
            onPressed: _syncContactsFromPhone,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Cari nama atau nomor HP...',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _filteredCustomers.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.people_outline, size: 64, color: Colors.grey[400]),
                            const SizedBox(height: 16),
                            Text('Belum ada pelanggan', style: TextStyle(color: Colors.grey[600])),
                          ],
                        ),
                      )
                    : ListView.builder(
                        itemCount: _filteredCustomers.length,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemBuilder: (context, index) {
                          final customer = _filteredCustomers[index];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              leading: CircleAvatar(
                                backgroundColor: Colors.blue.withOpacity(0.1),
                                child: Text(customer.name[0].toUpperCase(), style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.blue)),
                              ),
                              title: Text(customer.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(customer.phone, style: TextStyle(color: Colors.grey[600])),
                                  if (customer.address != null && customer.address!.isNotEmpty)
                                    Text(customer.address!, style: TextStyle(fontSize: 12, color: Colors.grey[500]), overflow: TextOverflow.ellipsis),
                                ],
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(icon: const Icon(Icons.edit, color: Colors.blue, size: 20), onPressed: () => _addOrEditCustomer(customer)),
                                  IconButton(icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20), onPressed: () => _deleteCustomer(customer)),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addOrEditCustomer(),
        icon: const Icon(Icons.add),
        label: const Text('Pelanggan Baru'),
        backgroundColor: Colors.blue,
      ),
    );
  }
}
