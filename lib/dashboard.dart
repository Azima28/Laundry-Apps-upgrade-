import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../database/models/user_model.dart';
import 'screens/machines/cuci_screen.dart';
import 'screens/machines/pengering_screen.dart';
import 'transactions/order_repository.dart';
import 'services/machine_status_service.dart';
import 'database/models/database_helper.dart';
import 'database/models/order_model.dart';
import 'database/models/machine_model.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:async';

class DashboardPage extends StatefulWidget {
  final UserModel? user;
  const DashboardPage({Key? key, this.user}) : super(key: key);

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int _selectedIndex = 0;
  final OrderRepository _orderRepo = OrderRepository();
  final MachineStatusService _statusService = MachineStatusService.instance;
  final DatabaseHelper _db = DatabaseHelper.instance;
  // Variables for Hubungi Pelanggan are moved to HubungiPelangganScreen


  // Palet Warna (Sama dengan CuciScreen)
  final Color primaryColor = const Color(0xFF4E80EE);
  final Color secondaryColor = const Color(0xFF7CA0F3);
  final Color backgroundColor = const Color(0xFFF5F7FA);

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    super.dispose();
  }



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
        _buildModernHeader(
          title: "Halo, $displayName",
          subtitle: "Selamat bekerja & semangat!",
        ),
        
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
            children: [
              // === SECTION: PESANAN BARU ===
              _buildSectionHeader('Pesanan Baru', Icons.shopping_bag_rounded),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: _buildPrimaryAction(
                    title: 'Pesan\nLaundry',
                    icon: Icons.local_laundry_service_rounded,
                    gradientColors: [const Color(0xFF4E80EE), const Color(0xFF7CA0F3)],
                    onTap: () => _navigate(context, '/pesan'),
                  )),
                  const SizedBox(width: 12),
                  Expanded(child: _buildPrimaryAction(
                    title: 'Pesan\nGosok',
                    icon: Icons.iron_rounded,
                    gradientColors: [const Color(0xFFF97316), const Color(0xFFFBBF24)],
                    onTap: () => _navigate(context, '/pesan_gosok'),
                  )),
                  const SizedBox(width: 12),
                  Expanded(child: _buildPrimaryAction(
                    title: 'Hubungi\nPelanggan',
                    icon: Icons.chat_rounded,
                    gradientColors: [const Color(0xFF22C55E), const Color(0xFF4ADE80)],
                    onTap: () => _navigate(context, '/hubungi_pelanggan'),
                  )),
                ],
              ),

              const SizedBox(height: 28),
              // === SECTION: RIWAYAT ===
              _buildSectionHeader('Riwayat', Icons.history_rounded),
              const SizedBox(height: 14),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _buildCompactTile(
                      title: 'Laundry',
                      icon: Icons.receipt_long_rounded,
                      color: const Color(0xFF14B8A6),
                      onTap: () => _navigate(context, '/history'),
                    )),
                    const SizedBox(width: 10),
                    Expanded(child: _buildCompactTile(
                      title: 'Gosok',
                      icon: Icons.iron_rounded,
                      color: const Color(0xFFE11D48),
                      onTap: () => _navigate(context, '/history_gosok'),
                    )),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _buildCompactTile(
                      title: 'Mesin Cuci',
                      icon: Icons.local_laundry_service_rounded,
                      color: const Color(0xFF6366F1),
                      onTap: () => _navigate(context, '/history_mesin_cuci'),
                    )),
                    const SizedBox(width: 10),
                    Expanded(child: _buildCompactTile(
                      title: 'Pengering',
                      icon: Icons.wb_sunny_rounded,
                      color: const Color(0xFFEAB308),
                      onTap: () => _navigate(context, '/history_pengering'),
                    )),
                  ],
                ),
              ),

              const SizedBox(height: 10),
              _buildCompactTile(
                title: 'Buku Besar (Global)',
                icon: Icons.account_balance_wallet_rounded,
                color: Colors.blueGrey,
                onTap: () => _navigate(context, '/global_history'),
              ),

              const SizedBox(height: 28),
              // === SECTION: KELOLA ===
              _buildSectionHeader('Kelola', Icons.tune_rounded),
              const SizedBox(height: 14),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _buildCompactTile(
                      title: 'Data Pelanggan',
                      icon: Icons.people_alt_rounded,
                      color: const Color(0xFF8B5CF6),
                      onTap: () => _navigate(context, '/customers'),
                    )),
                    const SizedBox(width: 10),
                    Expanded(child: _buildCompactTile(
                      title: 'Pengeluaran',
                      icon: Icons.receipt_long_rounded,
                      color: Colors.redAccent,
                      onTap: () => _navigate(context, '/pengeluaran'),
                    )),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _buildCompactTile(
                title: 'Restock Barang (Staff)',
                icon: Icons.inventory_rounded,
                color: Colors.orange,
                onTap: () => _navigate(context, '/restock'),
              ),
              
              if (widget.user?.role == 'admin') ...[
                const SizedBox(height: 28),
                _buildSectionHeader('Admin', Icons.admin_panel_settings_rounded),
                const SizedBox(height: 14),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [BoxShadow(color: primaryColor.withValues(alpha: 0.06), blurRadius: 15, offset: const Offset(0, 4))],
                  ),
                  child: Column(
                    children: [
                      _buildAdminRow(
                        label: 'Tambah Item Laundry',
                        icon: Icons.add_circle_rounded,
                        color: primaryColor,
                        onTap: () => _navigate(context, '/tambah_item'),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Divider(color: Colors.grey[200], height: 1),
                      ),
                      _buildAdminRow(
                        label: 'Tambah Item Gosok',
                        icon: Icons.add_circle_rounded,
                        color: const Color(0xFFF97316),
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

  Widget _buildSectionHeader(String title, IconData icon) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: primaryColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: primaryColor),
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.black87, letterSpacing: 0.3),
        ),
        const SizedBox(width: 12),
        Expanded(child: Container(height: 1.5, decoration: BoxDecoration(
          gradient: LinearGradient(colors: [primaryColor.withValues(alpha: 0.3), Colors.transparent]),
          borderRadius: BorderRadius.circular(1),
        ))),
      ],
    );
  }

  Widget _buildPrimaryAction({
    required String title,
    required IconData icon,
    required List<Color> gradientColors,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(color: gradientColors[0].withValues(alpha: 0.15), blurRadius: 15, offset: const Offset(0, 6)),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          splashColor: gradientColors[0].withValues(alpha: 0.1),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56, height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft, end: Alignment.bottomRight,
                      colors: gradientColors,
                    ),
                    boxShadow: [BoxShadow(color: gradientColors[0].withValues(alpha: 0.3), blurRadius: 10, offset: const Offset(0, 4))],
                  ),
                  child: Icon(icon, size: 26, color: Colors.white),
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.black87, height: 1.3),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCompactTile({
    required String title,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.grey.withValues(alpha: 0.06), blurRadius: 10, offset: const Offset(0, 3))],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          splashColor: color.withValues(alpha: 0.08),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 36, height: 36,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 18, color: color),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Colors.black87)),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded, color: Colors.grey[350], size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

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
                color: primaryColor.withValues(alpha: 0.3),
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
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 14),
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
        color: Colors.white.withValues(alpha: 0.1),
      ),
    );
  }

  Widget _headerIconBtn(IconData icon, VoidCallback onTap) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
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

  Widget _buildAdminRow({required String label, required IconData icon, required Color color, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 16),
            Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            const Spacer(),
            Icon(Icons.chevron_right_rounded, color: Colors.grey[400]),
          ],
        ),
      ),
    );
  }
}
