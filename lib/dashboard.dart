import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../database/models/user_model.dart';
import '../utils/app_colors.dart';
import '../utils/responsive.dart';
import 'screens/machines/cuci_screen.dart';
import 'screens/machines/pengering_screen.dart';
import 'screens/orders/desktop_pos_screen.dart';
import 'services/machine_status_service.dart';

class DashboardPage extends StatefulWidget {
  final UserModel? user;
  const DashboardPage({super.key, this.user});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int _selectedIndex = 0;
  bool _isSidebarExpanded = true;
  Timer? _clockTimer;
  String _currentTime = '';
  String _currentDate = '';

  final MachineStatusService _statusService = MachineStatusService.instance;

  @override
  void initState() {
    super.initState();
    _updateTime();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) => _updateTime());
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  void _updateTime() {
    final now = DateTime.now();
    String formattedDate;
    try {
      formattedDate = DateFormat('EEEE, dd MMM yyyy', 'id_ID').format(now);
    } catch (_) {
      formattedDate = DateFormat('EEEE, dd MMM yyyy').format(now);
    }

    if (mounted) {
      setState(() {
        _currentTime = DateFormat('HH:mm:ss').format(now);
        _currentDate = formattedDate;
      });
    }
  }

  void _navigate(BuildContext context, String route) {
    Navigator.pushNamed(context, route);
  }

  Future<void> _logout(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.logout_rounded, color: AppColors.danger),
            SizedBox(width: 8),
            Text('Konfirmasi Logout'),
          ],
        ),
        content: const Text('Apakah Anda yakin ingin keluar dari sesi kasir saat ini?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Keluar', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('user_id');
      if (context.mounted) {
        Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
      }
    }
  }

  Widget _buildMainBody() {
    switch (_selectedIndex) {
      case 0:
        return const DesktopPosScreen();
      case 1:
        return const CuciContent(items: 5, title: 'Status & Kontrol Mesin Cuci');
      case 2:
        return const PengeringContent(items: 3, title: 'Status & Kontrol Mesin Pengering');
      case 3:
        return _buildQuickDashboardView();
      default:
        return const DesktopPosScreen();
    }
  }

  Widget _buildQuickDashboardView() {
    final String displayName = widget.user?.username ?? 'Kasir';
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth > 1200 ? 3 : (constraints.maxWidth > 800 ? 2 : 1);

        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.primary, AppColors.secondary],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.2),
                    blurRadius: 15,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Halo, $displayName 👋',
                        style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Pusat Kontrol Operasional & Kasir Laundry Pro',
                        style: TextStyle(color: Colors.white70, fontSize: 14),
                      ),
                    ],
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () => setState(() => _selectedIndex = 0),
                    icon: const Icon(Icons.point_of_sale_rounded),
                    label: const Text('Buka Kasir POS (F1-F5)', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Quick Action Grid
            const Text('Akses Cepat Modul', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
            const SizedBox(height: 14),
            GridView.count(
              crossAxisCount: cols,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
              childAspectRatio: 2.3,
              children: [
                _buildActionCard(
                  title: 'Kasir POS Terpadu',
                  subtitle: 'Order Cuci, Gosok & Produk',
                  icon: Icons.point_of_sale_rounded,
                  color: AppColors.primary,
                  onTap: () => setState(() => _selectedIndex = 0),
                ),
                _buildActionCard(
                  title: 'Hubungi Pelanggan',
                  subtitle: 'Notifikasi WA Cucian Selesai',
                  icon: Icons.chat_rounded,
                  color: AppColors.success,
                  onTap: () => _navigate(context, '/hubungi_pelanggan'),
                ),
                _buildActionCard(
                  title: 'Buku Besar & Riwayat',
                  subtitle: 'Laporan Omzet & Keuangan',
                  icon: Icons.account_balance_wallet_rounded,
                  color: AppColors.secondary,
                  onTap: () => _navigate(context, '/global_history'),
                ),
                _buildActionCard(
                  title: 'Data Pelanggan (CRM)',
                  subtitle: 'Daftar Kontak & Langganan',
                  icon: Icons.people_alt_rounded,
                  color: const Color(0xFF8B5CF6),
                  onTap: () => _navigate(context, '/customers'),
                ),
                _buildActionCard(
                  title: 'Restock Barang',
                  subtitle: 'Update Stok Inventaris',
                  icon: Icons.inventory_2_rounded,
                  color: AppColors.warning,
                  onTap: () => _navigate(context, '/restock'),
                ),
                _buildActionCard(
                  title: 'Pengeluaran Toko',
                  subtitle: 'Pencatatan Biaya Operasional',
                  icon: Icons.receipt_long_rounded,
                  color: AppColors.danger,
                  onTap: () => _navigate(context, '/pengeluaran'),
                ),
              ],
            ),

            if (widget.user?.role == 'admin') ...[
              const SizedBox(height: 24),
              const Text('Manajemen Admin', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _buildActionCard(
                      title: 'Tambah Item Laundry',
                      subtitle: 'Master Data Layanan Cuci',
                      icon: Icons.add_circle_rounded,
                      color: AppColors.primary,
                      onTap: () => _navigate(context, '/tambah_item'),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: _buildActionCard(
                      title: 'Tambah Item Gosok',
                      subtitle: 'Master Data Tarif Setrika',
                      icon: Icons.add_circle_rounded,
                      color: AppColors.warning,
                      onTap: () => _navigate(context, '/tambah_item_gosok'),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: _buildActionCard(
                      title: 'Pengaturan Sistem & Printer',
                      subtitle: 'Hardware, Midtrans, Template',
                      icon: Icons.settings_rounded,
                      color: Colors.blueGrey,
                      onTap: () => _navigate(context, '/settings'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildActionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.textPrimary)),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String displayName = widget.user?.username ?? 'Kasir';
    final String role = widget.user?.role == 'admin' ? 'Administrator' : 'Staff Kasir';
    final isCompactScreen = Responsive.isTablet(context) || Responsive.isMobile(context);

    // Auto-collapse sidebar on smaller screens if not explicitly toggled
    final sidebarWidth = (_isSidebarExpanded && !isCompactScreen) ? 220.0 : 68.0;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          // ====================================================
          // 1. TOP APP BAR (Desktop Header)
          // ====================================================
          Container(
            height: 60,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              border: const Border(bottom: BorderSide(color: AppColors.border)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                IconButton(
                  icon: Icon(_isSidebarExpanded ? Icons.menu_open_rounded : Icons.menu_rounded),
                  tooltip: _isSidebarExpanded ? 'Ciutkan Sidebar' : 'Perluas Sidebar',
                  onPressed: () => setState(() => _isSidebarExpanded = !_isSidebarExpanded),
                ),
                const SizedBox(width: 8),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.local_laundry_service_rounded, color: AppColors.primary, size: 22),
                    ),
                    const SizedBox(width: 10),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'LAUNDRY POS PRO',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, letterSpacing: 0.5, color: AppColors.textPrimary),
                        ),
                        Text('Desktop POS & Operations', style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
                      ],
                    ),
                  ],
                ),
                const Spacer(),

                // Live Realtime Clock
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceAlt,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.access_time_rounded, size: 16, color: Colors.blueGrey.shade700),
                      const SizedBox(width: 6),
                      Text(
                        '$_currentTime  •  $_currentDate',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.blueGrey.shade800),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),

                // Active User Badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 12,
                        backgroundColor: AppColors.primary,
                        child: Text(
                          displayName.isNotEmpty ? displayName[0].toUpperCase() : 'K',
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(displayName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.textPrimary)),
                          Text(role, style: const TextStyle(color: AppColors.textSecondary, fontSize: 10)),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),

                // Settings button
                IconButton(
                  icon: const Icon(Icons.settings_outlined, color: Colors.blueGrey),
                  tooltip: 'Pengaturan',
                  onPressed: () => _navigate(context, '/settings'),
                ),

                // Logout button
                IconButton(
                  icon: const Icon(Icons.logout_rounded, color: AppColors.danger),
                  tooltip: 'Keluar Kasir',
                  onPressed: () => _logout(context),
                ),
              ],
            ),
          ),

          // ====================================================
          // 2. MAIN WORKSPACE: Sidebar + Content
          // ====================================================
          Expanded(
            child: Row(
              children: [
                // Left Collapsible Navigation Rail
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: sidebarWidth,
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    border: Border(right: BorderSide(color: AppColors.border)),
                  ),
                  child: Column(
                    children: [
                      const SizedBox(height: 12),
                      _buildNavItem(0, Icons.point_of_sale_rounded, 'Kasir POS (F1-F5)', sidebarWidth > 100),
                      _buildNavItem(1, Icons.local_laundry_service_rounded, 'Mesin Cuci', sidebarWidth > 100),
                      _buildNavItem(2, Icons.wb_sunny_rounded, 'Mesin Pengering', sidebarWidth > 100),
                      _buildNavItem(3, Icons.dashboard_rounded, 'Overview Hub', sidebarWidth > 100),
                      const Divider(height: 24, indent: 12, endIndent: 12, color: AppColors.border),

                      // Shortcut Action Tiles
                      _buildNavRouteItem(Icons.chat_rounded, 'Hubungi Pelanggan', '/hubungi_pelanggan', sidebarWidth > 100),
                      _buildNavRouteItem(Icons.account_balance_wallet_rounded, 'Buku Besar & Riwayat', '/global_history', sidebarWidth > 100),
                      _buildNavRouteItem(Icons.people_alt_rounded, 'Data Pelanggan', '/customers', sidebarWidth > 100),
                      _buildNavRouteItem(Icons.inventory_2_rounded, 'Restock Barang', '/restock', sidebarWidth > 100),
                      _buildNavRouteItem(Icons.receipt_long_rounded, 'Pengeluaran', '/pengeluaran', sidebarWidth > 100),

                      const Spacer(),

                      // Quick info at sidebar bottom
                      if (sidebarWidth > 100)
                        Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceAlt,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Status Mesin', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: AppColors.textPrimary)),
                                const SizedBox(height: 4),
                                ValueListenableBuilder<int>(
                                  valueListenable: _statusService.updates,
                                  builder: (context, _, __) {
                                    return Row(
                                      children: [
                                        Container(width: 8, height: 8, decoration: const BoxDecoration(color: AppColors.success, shape: BoxShape.circle)),
                                        const SizedBox(width: 6),
                                        const Text('IoT Server: Ready', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                                      ],
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // Main Content View
                Expanded(
                  child: _buildMainBody(),
                ),
              ],
            ),
          ),

          // ====================================================
          // 3. BOTTOM STATUS BAR (Hardware & System Status)
          // ====================================================
          Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: const BoxDecoration(
              color: AppColors.darkSurfaceAlt,
              border: Border(top: BorderSide(color: Color(0xFF334155))),
            ),
            child: const Row(
              children: [
                Icon(Icons.circle, color: Colors.greenAccent, size: 8),
                SizedBox(width: 6),
                Text('Database: Local SQLite (Ready)', style: TextStyle(color: Colors.white70, fontSize: 11)),
                SizedBox(width: 16),
                Icon(Icons.print_rounded, color: Colors.lightBlueAccent, size: 12),
                SizedBox(width: 6),
                Text('Printer: ESC/POS Thermal Ready', style: TextStyle(color: Colors.white70, fontSize: 11)),
                Spacer(),
                Text(
                  'Shortcut: [F1] Cari Item  |  [F2] Pelanggan  |  [F5] Bayar Lunas  |  [Esc] Batal',
                  style: TextStyle(color: Colors.white54, fontSize: 11, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavItem(int index, IconData icon, String label, bool isExpanded) {
    final isSelected = _selectedIndex == index;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        selected: isSelected,
        selectedTileColor: AppColors.primary.withValues(alpha: 0.1),
        leading: Icon(icon, color: isSelected ? AppColors.primary : AppColors.textSecondary, size: 22),
        title: isExpanded
            ? Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected ? AppColors.primary : AppColors.textPrimary,
                ),
              )
            : null,
        onTap: () => setState(() => _selectedIndex = index),
      ),
    );
  }

  Widget _buildNavRouteItem(IconData icon, String label, String route, bool isExpanded) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        leading: Icon(icon, color: AppColors.textSecondary, size: 20),
        title: isExpanded
            ? Text(
                label,
                style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
              )
            : null,
        onTap: () => _navigate(context, route),
      ),
    );
  }
}
