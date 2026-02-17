import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../database/models/user_model.dart';
import 'screens/machines/cuci_screen.dart';
import 'screens/machines/pengering_screen.dart';

class DashboardPage extends StatefulWidget {
  final UserModel? user;
  const DashboardPage({Key? key, this.user}) : super(key: key);

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int _selectedIndex = 0;

  // Palet Warna (Sama dengan CuciScreen)
  final Color primaryColor = const Color(0xFF4E80EE);
  final Color secondaryColor = const Color(0xFF7CA0F3);
  final Color backgroundColor = const Color(0xFFF5F7FA);

  void _navigate(BuildContext context, String route) {
    Navigator.pushNamed(context, route);
  }

  Future<void> _logout(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('user_id');
    Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
  }

  Widget _buildBodyContent(String displayName) {
    switch (_selectedIndex) {
      case 0:
        return _buildDashboardView(displayName);
      case 1:
        return const CuciContent(items: 5, title: 'Status Mesin Cuci');
      case 2:
        return const PengeringContent(items: 3, title: 'Status Mesin Pengering');
      default:
        return _buildDashboardView(displayName);
    }
  }

  @override
  Widget build(BuildContext context) {
    final String displayName = widget.user?.username ?? 'Kasir';

    return Scaffold(
      backgroundColor: backgroundColor, // Background Modern
      body: _buildBodyContent(displayName),
      
      // NAVIGATION BAR MODERN
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(30),
            topRight: Radius.circular(30),
          ),
          boxShadow: [
            BoxShadow(
              color: primaryColor.withOpacity(0.1),
              blurRadius: 20,
              offset: const Offset(0, -5),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(30),
            topRight: Radius.circular(30),
          ),
          child: BottomNavigationBar(
            backgroundColor: Colors.white,
            selectedItemColor: primaryColor,
            unselectedItemColor: Colors.grey[400],
            showUnselectedLabels: true,
            currentIndex: _selectedIndex,
            type: BottomNavigationBarType.fixed,
            elevation: 0,
            selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
            onTap: (index) => setState(() => _selectedIndex = index),
            items: const [
              BottomNavigationBarItem(
                icon: Icon(Icons.dashboard_rounded),
                label: 'Dashboard',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.local_laundry_service_rounded),
                label: 'Cuci',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.wb_sunny_rounded),
                label: 'Pengering',
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- VIEW: DASHBOARD ---
  Widget _buildDashboardView(String displayName) {
    return Column(
      children: [
        // Header Modern dengan Bubbles
        _buildModernHeader(
          title: "Halo, $displayName",
          subtitle: "Selamat bekerja & semangat!",
        ),
        
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 100),
            children: [
              const Text(
                "Menu Transaksi",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87),
              ),
              const SizedBox(height: 15),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                crossAxisSpacing: 15,
                mainAxisSpacing: 15,
                childAspectRatio: 1.1,
                children: [
                  _buildMenuCard(
                    title: 'Pesan Laundry',
                    icon: Icons.add_shopping_cart,
                    color: Colors.blueAccent,
                    onTap: () => _navigate(context, '/pesan'),
                  ),
                  _buildMenuCard(
                    title: 'Pesan Gosok',
                    icon: Icons.iron,
                    color: Colors.orangeAccent,
                    onTap: () => _navigate(context, '/pesan_gosok'),
                  ),
                  
                  _buildMenuCard(
                    title: 'History\nLaundry',
                    icon: Icons.history, // Icon history
                    color: Colors.teal,
                    onTap: () => _navigate(context, '/history'), // Pastikan route ini ada
                  ),
                  _buildMenuCard(
                    title: 'History\nGosok',
                    icon: Icons.iron, // Variasi icon
                    color: Colors.deepOrangeAccent,
                    onTap: () => _navigate(context, '/history_gosok'), // Pastikan route ini ada
                  ),
                  _buildMenuCard(
                    title: 'History\nMesin Cuci',
                    icon: Icons.local_laundry_service, // Variasi icon
                    color: Colors.deepOrangeAccent,
                    onTap: () => _navigate(context, '/history_mesin_cuci'), // Pastikan route ini ada
                  ),
                  _buildMenuCard(
                    title: 'History\nPengering',
                    icon: Icons.wb_sunny, // Variasi icon
                    color: Colors.deepOrangeAccent,
                    onTap: () => _navigate(context, '/history_pengering'), // Pastikan route ini ada
                  ),
                ],
              ),
              
              if (widget.user?.role == 'admin') ...[
                const SizedBox(height: 25),
                const Text(
                  "Admin Area",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87),
                ),
                const SizedBox(height: 15),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.05), blurRadius: 10)],
                  ),
                  child: Column(
                    children: [
                      _buildAdminRow(
                        label: 'Tambah Item Laundry',
                        icon: Icons.add_circle,
                        color: primaryColor,
                        onTap: () => _navigate(context, '/tambah_item'),
                      ),
                      const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Divider()),
                      _buildAdminRow(
                        label: 'Tambah Item Gosok',
                        icon: Icons.add_circle,
                        color: primaryColor,
                        onTap: () => _navigate(context, '/tambah_item_gosok'),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // --- WIDGET PENDUKUNG (MODERN THEME) ---

  Widget _buildModernHeader({required String title, required String subtitle}) {
    return Stack(
      children: [
        Container(
          padding: const EdgeInsets.only(top: 60, left: 24, right: 24, bottom: 40),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [primaryColor, secondaryColor],
            ),
            borderRadius: const BorderRadius.only(
              bottomLeft: Radius.circular(32),
              bottomRight: Radius.circular(32),
            ),
            boxShadow: [
              BoxShadow(
                color: primaryColor.withOpacity(0.3),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      style: TextStyle(color: Colors.white.withOpacity(0.9), fontSize: 14),
                    ),
                  ],
                ),
              ),
              Row(
                children: [
                  _headerIconBtn(Icons.settings, () => _navigate(context, '/settings')),
                  const SizedBox(width: 8),
                  _headerIconBtn(Icons.logout, () => _logout(context)),
                ],
              )
            ],
          ),
        ),
        // Dekorasi Bubbles agar sama persis dengan CuciScreen
        Positioned(top: -20, right: -20, child: _bubbleDecoration(100)),
        Positioned(top: 80, left: 20, child: _bubbleDecoration(40)),
      ],
    );
  }

  Widget _bubbleDecoration(double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withOpacity(0.1),
      ),
    );
  }

  Widget _headerIconBtn(IconData icon, VoidCallback onTap) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: IconButton(
        icon: Icon(icon, color: Colors.white, size: 20),
        onPressed: onTap,
        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
        padding: EdgeInsets.zero,
      ),
    );
  }

  Widget _buildMenuCard({required String title, required IconData icon, required Color color, required VoidCallback onTap}) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.08),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          splashColor: color.withOpacity(0.1),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 32, color: color),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.black87),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAdminRow({required String label, required IconData icon, required Color color, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8.0),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 16),
            Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            const Spacer(),
            Icon(Icons.chevron_right, color: Colors.grey[400]),
          ],
        ),
      ),
    );
  }
}