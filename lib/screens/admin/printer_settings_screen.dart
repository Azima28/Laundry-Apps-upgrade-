import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import '../../services/printer_service.dart';

class PrinterSettingsScreen extends StatefulWidget {
  const PrinterSettingsScreen({Key? key}) : super(key: key);

  @override
  _PrinterSettingsScreenState createState() => _PrinterSettingsScreenState();
}

class _PrinterSettingsScreenState extends State<PrinterSettingsScreen> {
  final TextEditingController _businessNameController = TextEditingController();
  final TextEditingController _businessAddressController = TextEditingController();
  final TextEditingController _businessPhoneController = TextEditingController();
  int _receiptWidth = 58;

  String _selectedName = '';
  String _selectedAddress = '';
  List<BluetoothInfo> _devices = [];
  bool _isLoading = false;
  bool _isConnecting = false;
  bool _isConnected = false;
  bool _btEnabled = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _checkBluetooth();
  }

  @override
  void dispose() {
    _businessNameController.dispose();
    _businessAddressController.dispose();
    _businessPhoneController.dispose();

    super.dispose();
  }

  Future<void> _checkBluetooth() async {
    final hasPermission = await PrinterService.requestPermissions();
    if (!hasPermission) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Izin Bluetooth/Lokasi diperlukan untuk mencari printer')),
        );
      }
    }
    
    final enabled = await PrintBluetoothThermal.bluetoothEnabled;
    if (mounted) setState(() => _btEnabled = enabled);
    if (enabled && hasPermission) _loadDevices();
  }

  Future<void> _loadDevices() async {
    final hasPermission = await PrinterService.requestPermissions();
    if (!hasPermission) return;
    
    setState(() => _isLoading = true);
    try {
      final List<BluetoothInfo> devices = await PrintBluetoothThermal.pairedBluetooths;
      final connected = await PrintBluetoothThermal.connectionStatus;
      if (mounted) {
        setState(() {
          _devices = devices;
          _isLoading = false;
          _isConnected = connected;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _connectDevice(String mac, String name) async {
    setState(() => _isConnecting = true);
    try {
      final bool result = await PrintBluetoothThermal.connect(macPrinterAddress: mac);
      if (mounted) {
        setState(() {
          _isConnecting = false;
          _isConnected = result;
          if (result) {
            _selectedName = name;
            _selectedAddress = mac;
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result ? '✅ Terhubung ke $name' : '❌ Gagal terhubung'),
            backgroundColor: result ? Colors.green : Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isConnecting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('❌ Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _disconnect() async {
    await PrintBluetoothThermal.disconnect;
    if (mounted) setState(() => _isConnected = false);
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _businessNameController.text = prefs.getString('business_name') ?? 'Laundry App';
      _businessAddressController.text = prefs.getString('business_address') ?? '';
      _businessPhoneController.text = prefs.getString('business_phone') ?? '';
      _receiptWidth = prefs.getInt('printer_receipt_width_mm') ?? 58;
      _selectedName = prefs.getString('printer_bt_name') ?? '';
      _selectedAddress = prefs.getString('printer_bt_address') ?? '';
    });
  }

  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('business_name', _businessNameController.text);
    await prefs.setString('business_address', _businessAddressController.text);
    await prefs.setString('business_phone', _businessPhoneController.text);
    await prefs.setString('printer_bt_name', _selectedName);
    await prefs.setString('printer_bt_address', _selectedAddress);
    await prefs.setInt('printer_receipt_width_mm', _receiptWidth);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('✅ Tersimpan'), backgroundColor: Colors.green),
      );
    }
  }

  Future<void> _testPrint() async {
    if (_selectedAddress.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Pilih & hubungkan printer dulu')));
      return;
    }

    final connected = await PrintBluetoothThermal.connectionStatus;
    if (!connected) {
      // Try to auto-connect
      final ok = await PrintBluetoothThermal.connect(macPrinterAddress: _selectedAddress);
      if (!ok) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('❌ Printer tidak terhubung'), backgroundColor: Colors.red),
        );
        return;
      }
    }

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('⏳ Mencetak...')));

    try {
      final bName = _businessNameController.text;
      final bAddr = _businessAddressController.text;
      final bPhone = _businessPhoneController.text;

      List<int> bytes = [];
      bytes += [0x1B, 0x40]; // init
      bytes += [0x1B, 0x61, 0x01]; // center
      bytes += '$bName\n'.codeUnits;
      if (bAddr.isNotEmpty) bytes += '$bAddr\n'.codeUnits;
      if (bPhone.isNotEmpty) bytes += 'Tel: $bPhone\n'.codeUnits;
      bytes += [0x1B, 0x61, 0x00]; // left
      bytes += '------------------------------\n'.codeUnits;
      bytes += 'Test Print Berhasil!\n'.codeUnits;
      bytes += 'Printer siap digunakan.\n'.codeUnits;
      bytes += '------------------------------\n'.codeUnits;
      bytes += '\n\n\n'.codeUnits;

      final result = await PrintBluetoothThermal.writeBytes(bytes);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result ? '✅ Berhasil!' : '❌ Gagal cetak'),
            backgroundColor: result ? Colors.green : Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('❌ Error: $e'), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Pengaturan Printer'), backgroundColor: Colors.indigo),
      body: ListView(
        padding: EdgeInsets.all(16),
        children: [
          // ═══ Bluetooth Status ═══
          if (!_btEnabled)
            Container(
              padding: EdgeInsets.all(14),
              margin: EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.red.withOpacity(0.3)),
              ),
              child: Row(children: [
                Icon(Icons.bluetooth_disabled, color: Colors.red),
                SizedBox(width: 12),
                Expanded(child: Text('Bluetooth mati. Nyalakan Bluetooth di pengaturan HP.', style: TextStyle(color: Colors.red[700]))),
                TextButton(onPressed: _checkBluetooth, child: Text('Cek Ulang')),
              ]),
            ),

          // ═══ Printer Terhubung ═══
          if (_selectedAddress.isNotEmpty)
            Container(
              padding: EdgeInsets.all(12),
              margin: EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [Colors.indigo.withOpacity(0.08), Colors.green.withOpacity(0.05)]),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _isConnected ? Colors.green.withOpacity(0.4) : Colors.orange.withOpacity(0.4)),
              ),
              child: Row(children: [
                Icon(Icons.print, color: _isConnected ? Colors.green : Colors.orange, size: 28),
                SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Printer Aktif', style: TextStyle(fontSize: 11, color: Colors.grey[600])),
                  Text(_selectedName, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  Row(children: [
                    Icon(Icons.circle, size: 8, color: _isConnected ? Colors.green : Colors.orange),
                    SizedBox(width: 4),
                    Text(_isConnected ? 'Terhubung' : 'Tersimpan (belum terhubung)',
                      style: TextStyle(fontSize: 11, color: _isConnected ? Colors.green : Colors.orange)),
                  ]),
                ])),
                if (_isConnected)
                  IconButton(icon: Icon(Icons.link_off, color: Colors.red, size: 20), onPressed: _disconnect, tooltip: 'Putuskan'),
              ]),
            ),

          // ═══ Step 1: Pilih Printer ═══
          _buildStepCard(
            step: '1', title: 'Pilih Printer', icon: Icons.bluetooth,
            child: Column(children: [
              Row(children: [
                Text('Perangkat Bluetooth:', style: TextStyle(fontWeight: FontWeight.w500, fontSize: 13)),
                Spacer(),
                TextButton.icon(
                  icon: Icon(Icons.refresh, size: 16),
                  label: Text('Refresh', style: TextStyle(fontSize: 12)),
                  onPressed: _loadDevices,
                ),
              ]),

              if (_isLoading)
                Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator())
              else if (_devices.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Column(children: [
                    Icon(Icons.bluetooth_disabled, size: 36, color: Colors.grey),
                    SizedBox(height: 8),
                    Text('Tidak ada perangkat', style: TextStyle(color: Colors.grey)),
                    SizedBox(height: 4),
                    Text('Pastikan printer sudah dipair lewat\npengaturan Bluetooth HP Anda',
                      textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 12)),
                  ]),
                )
              else
                ..._devices.map((device) {
                  final name = device.name;
                  final mac = device.macAdress;
                  final isSelected = _selectedAddress == mac;

                  return Container(
                    margin: EdgeInsets.only(bottom: 4),
                    decoration: BoxDecoration(
                      color: isSelected ? Colors.indigo.withOpacity(0.07) : null,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: isSelected ? Colors.indigo : Colors.grey.withOpacity(0.2)),
                    ),
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                      leading: Icon(
                        isSelected && _isConnected ? Icons.print : Icons.bluetooth,
                        color: isSelected ? Colors.indigo : Colors.grey,
                        size: 22,
                      ),
                      title: Text(name, style: TextStyle(fontSize: 13, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
                      subtitle: Text(mac, style: TextStyle(fontSize: 10, color: Colors.grey)),
                      trailing: _isConnecting && _selectedAddress == mac
                          ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : isSelected && _isConnected
                              ? Icon(Icons.check_circle, color: Colors.green, size: 20)
                              : SizedBox(
                                  height: 30,
                                  child: ElevatedButton(
                                    onPressed: _isConnecting ? null : () => _connectDevice(mac, name),
                                    child: Text(isSelected ? 'Hubungkan' : 'Pilih & Hubungkan', style: TextStyle(fontSize: 10, color: Colors.white)),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.indigo,
                                      padding: EdgeInsets.symmetric(horizontal: 8),
                                    ),
                                  ),
                                ),
                      onTap: _isConnecting ? null : () => _connectDevice(mac, name),
                    ),
                  );
                }),
            ]),
          ),

          SizedBox(height: 16),

          // ═══ Step 2: Info Struk ═══
          _buildStepCard(
            step: '2', title: 'Info Struk', icon: Icons.receipt_long,
            child: Column(children: [
              _buildTextField(_businessNameController, 'Nama Bisnis', Icons.store, 'Laundry App'),
              SizedBox(height: 10),
              _buildTextField(_businessAddressController, 'Alamat', Icons.location_on, 'Jl. Contoh No. 1'),
              SizedBox(height: 10),
              _buildTextField(_businessPhoneController, 'Telepon', Icons.phone, '+62 812 xxx', keyboardType: TextInputType.phone),
              SizedBox(height: 10),
              // Dropdown ukuran struk
              InputDecorator(
                decoration: InputDecoration(
                  labelText: 'Ukuran Struk',
                  prefixIcon: Icon(Icons.straighten, size: 20),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  isDense: true,
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    value: _receiptWidth,
                    isExpanded: true,
                    items: [
                      DropdownMenuItem(value: 48, child: Text('48 mm (Kecil)')),
                      DropdownMenuItem(value: 58, child: Text('58 mm (Standar)')),
                      DropdownMenuItem(value: 72, child: Text('72 mm')),
                      DropdownMenuItem(value: 80, child: Text('80 mm (Lebar)')),
                    ],
                    onChanged: (v) { if (v != null) setState(() => _receiptWidth = v); },
                  ),
                ),
              ),
            ]),
          ),

          SizedBox(height: 16),

          // ═══ Step 3: Simpan & Test ═══
          _buildStepCard(
            step: '3', title: 'Simpan & Test', icon: Icons.save,
            child: Column(children: [
              ElevatedButton.icon(
                icon: Icon(Icons.save, color: Colors.white),
                label: Text('Simpan', style: TextStyle(color: Colors.white, fontSize: 16)),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.indigo, minimumSize: Size(double.infinity, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                onPressed: _saveSettings,
              ),
              SizedBox(height: 10),
              OutlinedButton.icon(
                icon: Icon(Icons.print),
                label: Text('Test Print'),
                style: OutlinedButton.styleFrom(minimumSize: Size(double.infinity, 44), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                onPressed: _testPrint,
              ),
            ]),
          ),
          SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildStepCard({required String step, required String title, required IconData icon, required Widget child}) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 28, height: 28, decoration: BoxDecoration(color: Colors.indigo, shape: BoxShape.circle),
              child: Center(child: Text(step, style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)))),
            SizedBox(width: 10),
            Icon(icon, color: Colors.indigo, size: 20),
            SizedBox(width: 6),
            Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ]),
          Divider(height: 20),
          child,
        ]),
      ),
    );
  }

  Widget _buildTextField(TextEditingController c, String label, IconData icon, String hint, {TextInputType? keyboardType}) {
    return TextField(
      controller: c, keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label, hintText: hint,
        prefixIcon: Icon(icon, size: 20),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        isDense: true,
      ),
    );
  }
}
