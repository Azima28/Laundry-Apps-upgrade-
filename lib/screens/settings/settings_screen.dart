import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        backgroundColor: Colors.indigo,
      ),
      body: ListView(
        children: [
          ListTile(
            leading: Icon(Icons.person),
            title: Text('Profile'),
            subtitle: Text('Edit profile and account details'),
            onTap: () {},
          ),
          Divider(),
          ListTile(
            leading: Icon(Icons.notifications),
            title: Text('Notifications'),
            subtitle: Text('Manage notification preferences'),
            onTap: () {},
          ),
          Divider(),
          ListTile(
            leading: Icon(Icons.lock),
            title: Text('Privacy & Security'),
            onTap: () {},
          ),
          Divider(),
          ListTile(
            leading: Icon(Icons.info),
            title: Text('About'),
            subtitle: Text('App version and licenses'),
            onTap: () {},
          ),
          Divider(),
          ListTile(
            leading: Icon(Icons.print),
            title: Text('Printer Settings'),
            subtitle: Text('Configure printer options'),
            onTap: () => Navigator.pushNamed(context, '/printer_settings'),
          ),
          Divider(),
          ListTile(
            leading: Icon(Icons.payment),
            title: Text('Payment Settings'),
            subtitle: Text('Configure payment options'),
            onTap: () => Navigator.pushNamed(context, '/payment_settings'),
          ),
          Divider(),
          ListTile(
            leading: Icon(Icons.local_laundry_service),
            title: Text('Laundry Settings'),
            subtitle: Text('Configure laundry options'),
            onTap: () => Navigator.pushNamed(context, '/laundry_settings'),
          ),
          Divider(),
          ListTile(
            leading: Icon(Icons.message),
            title: Text('WhatsApp Settings'),
            subtitle: Text('Custom pesan ke pelanggan'),
            onTap: () => _showWhatsAppSettingsDialog(context),
          ),
          Divider(),
        ],
      ),
    );
  }

  Future<void> _showWhatsAppSettingsDialog(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    final currentTemplate = prefs.getString('wa_template') ?? 'Halo Kak {name}, pesanan laundry/gosok Kakak sudah siap. Bisa segera diambil ya. Terima kasih! - Laundry App';
    final ctrl = TextEditingController(text: currentTemplate);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Template WhatsApp'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Gunakan {name} untuk nama pelanggan.', style: TextStyle(fontSize: 12, color: Colors.grey)),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              maxLines: 4,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'Masukkan template pesan...',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () async {
              await prefs.setString('wa_template', ctrl.text);
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Template disimpan')));
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }
}
