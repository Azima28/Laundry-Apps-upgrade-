import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LaundrySettingsScreen extends StatefulWidget {
  const LaundrySettingsScreen({Key? key}) : super(key: key);

  @override
  State<LaundrySettingsScreen> createState() => _LaundrySettingsScreenState();
}

class _LaundrySettingsScreenState extends State<LaundrySettingsScreen> {
  bool _bypassMode = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _bypassMode = prefs.getBool('bypass_mode') ?? false;
      _isLoading = false;
    });
  }

  Future<void> _setBypassMode(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('bypass_mode', value);
    setState(() {
      _bypassMode = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Laundry Settings'),
        backgroundColor: Colors.indigo,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                // Bypass Mode Section
                Container(
                  margin: const EdgeInsets.all(16),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _bypassMode
                        ? Colors.orange.shade50
                        : Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _bypassMode
                          ? Colors.orange.shade300
                          : Colors.grey.shade300,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.offline_bolt,
                            color: _bypassMode ? Colors.orange : Colors.grey,
                            size: 28,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Mode Bypass',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _bypassMode ? 'Aktif' : 'Nonaktif',
                                  style: TextStyle(
                                    color: _bypassMode
                                        ? Colors.orange
                                        : Colors.grey,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: _bypassMode,
                            onChanged: _setBypassMode,
                            activeColor: Colors.orange,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'Jika diaktifkan, mesin akan langsung dicatat sebagai "selesai" tanpa mengirim request ke URL mesin. Berguna untuk mode offline atau testing.',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.black87,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.local_laundry_service),
                  title: const Text('Mesin Cuci Settings'),
                  subtitle: const Text('Add, edit or remove washing machines'),
                  onTap: () => Navigator.pushNamed(context, '/mesin'),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.local_laundry_service_outlined),
                  title: const Text('Pengering Settings'),
                  subtitle: const Text('Add, edit or remove drying machines'),
                  onTap: () => Navigator.pushNamed(context, '/mesin_pengering'),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.settings),
                  title: const Text('Setelan tambahan mesin cuci'),
                  subtitle: const Text(
                    'Mengatur opsi lanjutan untuk mesin cuci',
                  ),
                  onTap: () =>
                      Navigator.pushNamed(context, '/mesin_cuci_settings'),
                ),
                const Divider(),
              ],
            ),
    );
  }
}
