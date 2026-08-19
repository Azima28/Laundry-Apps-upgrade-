import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'dart:async';

import '../../services/machine_status_service.dart';
import '../../transactions/order_repository.dart';
import '../../utils/globals.dart';
import '../../database/models/order_model.dart';
import '../../database/models/database_helper.dart';
import '../../database/models/machine_model.dart';
import '../../services/notification_service.dart';
import '../../utils/app_colors.dart';
import '../../utils/responsive.dart';

class PengeringScreen extends StatelessWidget {
  final int items;
  final String title;

  const PengeringScreen({
    super.key,
    this.items = 5,
    this.title = 'Status Mesin Pengering',
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: PengeringContent(items: items, title: title),
    );
  }
}

class PengeringContent extends StatefulWidget {
  final int items;
  final String title;

  const PengeringContent({
    super.key,
    this.items = 5,
    this.title = 'Status Mesin Pengering',
  });

  @override
  State<PengeringContent> createState() => _PengeringContentState();
}

class _PengeringContentState extends State<PengeringContent> {
  final OrderRepository _orderRepo = OrderRepository();
  final DatabaseHelper _db = DatabaseHelper.instance;
  List<Map<String, dynamic>> _activeOrders = [];
  List<MachineModel> _machines = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadActiveOrders();
    _loadMachines();
    MachineStatusService.instance.updates.addListener(_onServiceUpdate);
  }

  @override
  void dispose() {
    MachineStatusService.instance.updates.removeListener(_onServiceUpdate);
    super.dispose();
  }

  void _onServiceUpdate() {
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _loadMachines() async {
    try {
      final items = await _db.getAllMachines(type: 'pengering');
      final ordered = await _applySavedOrder(items);
      if (mounted) {
        setState(() => _machines = ordered);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _machines = []);
      }
    }
  }

  Future<List<MachineModel>> _applySavedOrder(List<MachineModel> items) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final order = prefs.getStringList('machines_order_pengering') ?? [];
      if (order.isEmpty) return items;
      final Map<String, MachineModel> map = {for (var m in items) m.name: m};
      final List<MachineModel> ordered = [];
      for (var name in order) {
        if (map.containsKey(name)) ordered.add(map[name]!);
      }
      for (var m in items) {
        if (!ordered.any((om) => om.name == m.name)) ordered.add(m);
      }
      return ordered;
    } catch (_) {
      return items;
    }
  }

  Future<void> _loadActiveOrders() async {
    if (mounted) {
      setState(() => _isLoading = true);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final userId = prefs.getInt('user_id');
      final orders = await _orderRepo.getAllOrders(userId: userId);

      final List<Order> dryingOrders = orders.where((order) {
        final items = order.items;
        return items.any((item) {
              final name = item.itemName.toLowerCase();
              return item.machineType == 'pengering' ||
                  name.contains('kering') ||
                  name.contains('pengering') ||
                  name.contains('dry');
            }) &&
            order.status.toLowerCase() != 'completed';
      }).toList();

      dryingOrders.sort((a, b) {
        DateTime da = _parseOrderDate(a.orderDate);
        DateTime db = _parseOrderDate(b.orderDate);
        return da.compareTo(db);
      });

      final List<Map<String, dynamic>> expanded = [];
      final db = await _db.database;
      for (final order in dryingOrders) {
        final dryItems = order.items.where((it) {
          final name = it.itemName.toLowerCase();
          return it.machineType == 'pengering' ||
              name.contains('kering') ||
              name.contains('pengering') ||
              name.contains('dry');
        }).toList();

        if (dryItems.isEmpty) {
          expanded.add({'order': order, 'key': "${order.id}_0"});
        } else {
          int totalQty = dryItems.fold<int>(0, (s, it) => s + it.quantity);

          final usageResult = await db.rawQuery(
            '''
            SELECT COUNT(*) as cnt
            FROM machine_usage_history muh
            LEFT JOIN machines m ON muh.machine_id = m.id
            WHERE muh.order_id = ? AND muh.status = 'Success' AND (m.machine_type = 'pengering' OR muh.machine_name LIKE '%pengering%' OR muh.machine_name LIKE '%dry%')
            ''',
            [order.id],
          );
          int usedQty =
              usageResult.isNotEmpty ? (usageResult[0]['cnt'] as int) : 0;
          int remainingQty = (totalQty - usedQty).clamp(0, 999999);

          for (int i = 0; i < remainingQty; i++) {
            expanded.add({'order': order, 'key': "${order.id}_$i"});
          }
        }
      }

      if (mounted) {
        setState(() {
          _activeOrders = expanded;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _activeOrders = []);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _openMachinePicker(Map<String, dynamic> item) {
    final Order order = item['order'];
    final isDesktopOrTablet =
        Responsive.isDesktop(context) || Responsive.isTablet(context);

    if (isDesktopOrTablet) {
      showDialog(
        context: context,
        builder: (ctx) {
          return Dialog(
            backgroundColor: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 24,
              vertical: 24,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680, maxHeight: 620),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.primaryBg,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.wb_sunny_rounded,
                            color: AppColors.primary,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Pilih Mesin Pengering',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${order.customerName} (#${order.id})',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            color: AppColors.textMuted,
                          ),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Divider(color: AppColors.divider, height: 1),
                    const SizedBox(height: 16),
                    _buildStatusLegend(),
                    const SizedBox(height: 16),
                    Flexible(
                      child: SingleChildScrollView(
                        child: ValueListenableBuilder<int>(
                          valueListenable: MachineStatusService.instance.updates,
                          builder: (context, _, __) {
                            return _buildMachineGrid(item, isDesktop: true);
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    } else {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) {
          return Container(
            decoration: const BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: const EdgeInsets.only(top: 12, bottom: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: AppColors.borderDark,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24.0,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.primaryBg,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.wb_sunny_rounded,
                          color: AppColors.primary,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Pilih Mesin Pengering',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            Text(
                              order.customerName,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(color: AppColors.divider, height: 24),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _buildStatusLegend(),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: SingleChildScrollView(
                      child: ValueListenableBuilder<int>(
                        valueListenable: MachineStatusService.instance.updates,
                        builder: (context, _, __) {
                          return _buildMachineGrid(item, isDesktop: false);
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    }
  }

  Widget _buildStatusLegend() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _buildLegendItem(AppColors.success, 'Siap / Idle'),
        const SizedBox(width: 16),
        _buildLegendItem(AppColors.danger, 'Berjalan / Sibuk'),
        const SizedBox(width: 16),
        _buildLegendItem(AppColors.warning, 'Perlu Perhatian'),
      ],
    );
  }

  Widget _buildLegendItem(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildMachineGrid(Map<String, dynamic> item, {required bool isDesktop}) {
    if (_machines.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            children: [
              Icon(Icons.wb_sunny_outlined, size: 48, color: Colors.grey.shade400),
              const SizedBox(height: 8),
              const Text('Belum ada mesin pengering yang terdaftar', style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              const Text('Silakan tambahkan mesin pengering fisik di menu Pengaturan Admin.', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
            ],
          ),
        ),
      );
    }

    final List<MachineModel> displayMachines = _machines;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: isDesktop ? 4 : 3,
        childAspectRatio: 1.05,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: displayMachines.length,
      itemBuilder: (context, index) {
        final machine = displayMachines[index];
        String displayName =
            (machine.key.isNotEmpty) ? machine.key : machine.name;
        if (displayName.toLowerCase().startsWith('sensor.')) {
          displayName = displayName.substring(7);
        }
        return _buildMachineBoxFromModel(
          machine,
          displayName,
          () => _confirmAndAssign(item, machine.id ?? 0, displayName),
        );
      },
    );
  }

  Widget _buildMachineBoxFromModel(
    MachineModel machine,
    String displayName,
    VoidCallback onTap,
  ) {
    final service = MachineStatusService.instance;
    final states = service.states;

    String normalize(String s) {
      String result = s.toLowerCase().replaceAll(' ', '_');
      if (result.startsWith('sensor.')) {
        result = result.substring(7);
      }
      return result;
    }

    dynamic entry;
    final normalizedName = normalize(machine.name);
    final normalizedDisplay = normalize(displayName);

    entry = states[machine.name] ?? states[displayName];
    entry ??=
        states['sensor.${machine.name}'] ?? states['sensor.$displayName'];

    if (entry == null) {
      for (final key in states.keys) {
        final normalizedKey = normalize(key);
        if (normalizedKey == normalizedName ||
            normalizedKey == normalizedDisplay) {
          entry = states[key];
          break;
        }
      }
    }

    String state = 'READY';
    String runState = 'Idle';
    String machineStatus = 'ready';
    String remain = '';

    if (entry != null) {
      state = (entry['state'] ?? 'Ready').toString().toUpperCase();
      runState = (entry['run_state'] ?? 'Idle').toString();
      machineStatus = (entry['status'] ?? 'ready').toString().toLowerCase();
      remain = (entry['remain_time'] ?? '').toString();
    }

    final int minutes = _parseRemainMinutes(remain);
    final bool isStatusUnready = machineStatus != 'ready';
    final bool isStateReady = state == 'READY';

    Color iconColor;
    Color bg;
    Color border;
    bool canClick = false;

    if (isStatusUnready) {
      iconColor = AppColors.warning;
      bg = AppColors.warningBg;
      border = AppColors.warning.withValues(alpha: 0.35);
      canClick = false;
    } else if (!isStateReady) {
      iconColor = AppColors.danger;
      bg = AppColors.dangerBg;
      border = AppColors.danger.withValues(alpha: 0.35);
      canClick = true;
    } else {
      iconColor = AppColors.success;
      bg = AppColors.successBg;
      border = AppColors.success.withValues(alpha: 0.35);
      canClick = true;
    }

    final bool isActivating = service.isActivating(machine.id ?? 0);

    return InkWell(
      onTap: (canClick && !isActivating) ? onTap : null,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: iconColor.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isActivating)
              Padding(
                padding: const EdgeInsets.only(bottom: 6.0),
                child: SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    valueColor: AlwaysStoppedAnimation<Color>(iconColor),
                  ),
                ),
              )
            else
              Icon(
                Icons.wb_sunny_rounded,
                size: 32,
                color: iconColor,
              ),
            const SizedBox(height: 6),
            Text(
              displayName,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: AppColors.textPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                minutes > 0 ? '${minutes}m • $runState' : runState,
                style: TextStyle(
                  fontSize: 11,
                  color: iconColor,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  int _parseRemainMinutes(String remain) {
    if (remain.isEmpty) return 0;
    try {
      final parts = remain.split(':');
      if (parts.length >= 2) {
        final h = int.tryParse(parts[0]) ?? 0;
        final m = int.tryParse(parts[1]) ?? 0;
        return h * 60 + m;
      }
    } catch (_) {}
    return 0;
  }

  String _sanitizeName(String name) {
    return name.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_').toLowerCase();
  }

  Future<void> _confirmAndAssign(
    Map<String, dynamic> item,
    int machineId,
    String machineName,
  ) async {
    final Order order = item['order'];

    final prefs = await SharedPreferences.getInstance();
    final bypassMode = prefs.getBool('bypass_mode') ?? false;

    if (!mounted) return;

    if (bypassMode) {
      Navigator.of(context).pop();

      final machine = _machines.firstWhere(
        (m) => (m.id ?? 0) == machineId,
        orElse: () => MachineModel(
          id: machineId,
          name: machineName,
          url: '',
          key: '',
          createdAt: DateTime.now(),
        ),
      );

      await _handleSuccessfulStart(order, machineId, machine, simulated: true);
      return;
    }

    final service = MachineStatusService.instance;
    final states = service.states;

    String normalize(String s) {
      String result = s.toLowerCase().replaceAll(' ', '_');
      if (result.startsWith('sensor.')) {
        result = result.substring(7);
      }
      return result;
    }

    final normalizedName = normalize(machineName);
    dynamic entry;
    for (final key in states.keys) {
      if (normalize(key) == normalizedName) {
        entry = states[key];
        break;
      }
    }

    final state = (entry?['state'] ?? 'Ready').toString().toUpperCase();
    final isRunning = state != 'READY';

    if (isRunning) {
      final proceedAnyway = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: AppColors.warning,
                size: 26,
              ),
              const SizedBox(width: 8),
              const Text(
                'Peringatan',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          content: Text(
            'Mesin "$machineName" sedang dalam status "$state".\n\nApakah Anda yakin ingin tetap menjalankan mesin ini?',
            style: const TextStyle(color: AppColors.textSecondary, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(
                'Batal',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.warning,
                foregroundColor: AppColors.textInverse,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Tetap Jalankan'),
            ),
          ],
        ),
      );

      if (proceedAnyway != true) return;
    }

    if (!mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Konfirmasi',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          'Jalankan $machineName untuk pesanan ${order.customerName}?',
          style: const TextStyle(color: AppColors.textSecondary, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Batal',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.textInverse,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 0,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Jalankan'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      if (!mounted) return;
      Navigator.of(context).pop();
      _assignMachine(item, machineId);
    }
  }

  Future<void> _assignMachine(
    Map<String, dynamic> item,
    int machineNumber,
  ) async {
    final Order order = item['order'];
    final machine = _machines.firstWhere(
      (m) => (m.id ?? 0) == machineNumber,
      orElse: () => MachineModel(
        id: machineNumber,
        name: 'Pengering $machineNumber',
        url: '',
        key: '',
        createdAt: DateTime.now(),
      ),
    );

    final prefs = await SharedPreferences.getInstance();
    final bypassMode = prefs.getBool('bypass_mode') ?? false;

    if (bypassMode) {
      await _handleSuccessfulStart(
        order,
        machine.id!,
        machine,
        simulated: true,
      );
      return;
    }

    String endpoint = '';
    final service = MachineStatusService.instance;
    final states = service.states;
    final entry = states[machine.name] ?? states[machine.key];
    if (entry != null &&
        entry['url'] != null &&
        entry['url'].toString().isNotEmpty) {
      endpoint = entry['url'].toString();
    } else if (machine.url.isNotEmpty) {
      endpoint = machine.url;
    }

    if (endpoint.isNotEmpty) {
      final sanitizedName = _sanitizeName(order.customerName);
      if (endpoint.endsWith('/on')) {
        endpoint = '$endpoint/$sanitizedName';
      } else if (!endpoint.contains('/on')) {
        endpoint = endpoint.endsWith('/')
            ? '${endpoint}on/$sanitizedName'
            : '$endpoint/on/$sanitizedName';
      }

      _callMachineEndpoint(endpoint, item, machineNumber, machine);
    } else {
      _handleSuccessfulStart(order, machine.id!, machine, simulated: true);
    }
  }

  Future<bool> _isAllDryingDone(Order order) async {
    final db = await _db.database;
    final dryItems = order.items.where((it) {
      String name = it.itemName.toLowerCase();
      return it.machineType == 'pengering' ||
          name.contains('kering') ||
          name.contains('pengering') ||
          name.contains('dry');
    }).toList();

    if (dryItems.isEmpty) return true;

    int totalQty = dryItems.fold<int>(0, (s, it) => s + it.quantity);
    final usageResult = await db.rawQuery(
      '''
      SELECT COUNT(*) as cnt
      FROM machine_usage_history muh
      LEFT JOIN machines m ON muh.machine_id = m.id
      WHERE muh.order_id = ? AND muh.status = 'Success' AND (m.machine_type = 'pengering' OR muh.machine_name LIKE '%pengering%' OR muh.machine_name LIKE '%dry%')
      ''',
      [order.id],
    );
    int usedQty = usageResult.isNotEmpty ? (usageResult[0]['cnt'] as int) : 0;
    return usedQty >= totalQty;
  }

  Future<void> _handleSuccessfulStart(
    Order order,
    int machineId,
    MachineModel machine, {
    bool simulated = false,
    int? historyId,
  }) async {
    final now = DateTime.now();
    try {
      final machineName = machine.name.isNotEmpty
          ? machine.name
          : 'Pengering $machineId';

      if (historyId != null) {
        await _db.updateMachineUsageStatus(
          historyId: historyId,
          status: 'Success',
        );
      } else {
        await _db.recordMachineUsage(
          orderId: order.id!,
          machineId: machineId,
          machineName: machineName,
          customerName: order.customerName,
          startedAt: now,
          status: 'Success',
        );
      }

      if (await _isAllDryingDone(order)) {
        await _db.assignMachineToOrder(order.id!, machineId, now);
      }

      if (mounted) {
        await _loadActiveOrders();
      }

      Globals.showSuccessSnackBar(
        simulated
            ? 'Mesin $machineName berhasil diasosiasikan (Simulasi)!'
            : 'Mesin $machineName berhasil dinyalakan!',
      );

      await NotificationService.instance.showNotification(
        title: 'Mesin $machineName',
        body: simulated
            ? 'Berhasil diasosiasikan (Simulasi)'
            : 'Berhasil dinyalakan',
      );
    } catch (e) {
      Globals.showErrorSnackBar('Gagal menyelesaikan proses mesin: $e');
    }
  }

  Future<void> _callMachineEndpoint(
    String endpoint,
    Map<String, dynamic> item,
    int machineId,
    MachineModel machine,
  ) async {
    final Order order = item['order'];
    final String orderKey = item['key'];
    final service = MachineStatusService.instance;
    if (service.isActivating(machineId)) return;
    service.setActivating(machineId, true);
    service.setOrderProcessing(orderKey, true);
    try {
      final uri = Uri.parse(endpoint);
      final resp = await http.get(uri).timeout(const Duration(seconds: 15));
      final String body = resp.body.toLowerCase().trim();

      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        if (body.contains('gagal kirim ke mesin')) {
          service.setOrderFailed(orderKey, true);
          Globals.showErrorSnackBar('Gagal: Masalah koneksi ke mesin.');
          await NotificationService.instance.showNotification(
            title: 'Mesin ${machine.name}',
            body: 'Gagal koneksi ke mesin',
          );
        } else if (body.contains('unready')) {
          service.setOrderFailed(orderKey, true);
          Globals.showErrorSnackBar(
            'Gagal: Mesin sedang menyala dan tidak bisa dihidupkan.',
          );
        } else {
          service.setOrderProcessing(orderKey, false);
          service.updateMachineStatus(machine.name, 'unready');
          await _handleSuccessfulStart(order, machineId, machine);
        }
      } else {
        service.setOrderFailed(orderKey, true);
        Globals.showErrorSnackBar(
          'Gagal menyalakan mesin: Respon ${resp.statusCode}',
        );
      }
    } catch (e) {
      service.setOrderFailed(orderKey, true);
      Globals.showErrorSnackBar('Error koneksi mesin. Cek URL/Jaringan.');
      await NotificationService.instance.showNotification(
        title: 'Mesin ${machine.name}',
        body: 'Error koneksi mesin. Cek URL/Jaringan.',
      );
    } finally {
      service.setActivating(machineId, false);
    }
  }

  DateTime _parseOrderDate(dynamic val) {
    if (val == null) return DateTime.fromMillisecondsSinceEpoch(0);
    if (val is DateTime) return val;
    if (val is String) {
      try {
        return DateTime.parse(val);
      } catch (_) {
        return DateTime.fromMillisecondsSinceEpoch(0);
      }
    }
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.day.toString().padLeft(2, '0')}/${dateTime.month.toString().padLeft(2, '0')} • ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
  }

  int get _readyMachineCount {
    final service = MachineStatusService.instance;
    final states = service.states;
    int count = 0;
    for (var m in _machines) {
      final entry = states[m.name] ?? states[m.key];
      final state = (entry?['state'] ?? 'Ready').toString().toUpperCase();
      final machineStatus =
          (entry?['status'] ?? 'ready').toString().toLowerCase();
      if (state == 'READY' && machineStatus == 'ready') {
        count++;
      }
    }
    return count;
  }

  int get _runningMachineCount {
    final service = MachineStatusService.instance;
    final states = service.states;
    int count = 0;
    for (var m in _machines) {
      final entry = states[m.name] ?? states[m.key];
      final state = (entry?['state'] ?? 'Ready').toString().toUpperCase();
      if (state != 'READY') {
        count++;
      }
    }
    return count;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _buildModernHeader(context),
        Expanded(
          child: _isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                )
              : _activeOrders.isEmpty
                  ? _buildEmptyState()
                  : RefreshIndicator(
                      onRefresh: _loadActiveOrders,
                      color: AppColors.primary,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final width = constraints.maxWidth;
                          final isWideDesktop = width >= 1100;
                          final isTabletOrDesktop = width >= 700;

                          if (isTabletOrDesktop) {
                            final int columns = isWideDesktop ? 3 : 2;
                            return GridView.builder(
                              padding: const EdgeInsets.fromLTRB(24, 20, 24, 100),
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: columns,
                                crossAxisSpacing: 16,
                                mainAxisSpacing: 16,
                                childAspectRatio: isWideDesktop ? 2.1 : 1.95,
                              ),
                              itemCount: _activeOrders.length,
                              itemBuilder: (context, idx) {
                                return _buildOrderCard(_activeOrders[idx]);
                              },
                            );
                          }

                          return ListView.separated(
                            padding:
                                const EdgeInsets.fromLTRB(16, 16, 16, 100),
                            itemCount: _activeOrders.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 14),
                            itemBuilder: (context, idx) {
                              return _buildOrderCard(_activeOrders[idx]);
                            },
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }

  Widget _buildModernHeader(BuildContext context) {
    final isDesktop = Responsive.isDesktop(context);

    return Stack(
      children: [
        Container(
          padding: EdgeInsets.only(
            top: isDesktop ? 32 : 54,
            left: 24,
            right: 24,
            bottom: 28,
          ),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.primary, AppColors.secondary],
            ),
            borderRadius: const BorderRadius.only(
              bottomLeft: Radius.circular(28),
              bottomRight: Radius.circular(28),
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.25),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: const TextStyle(
                            color: AppColors.textInverse,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Pantau antrian & kontrol IoT mesin pengering',
                          style: TextStyle(
                            color: AppColors.textInverse.withValues(alpha: 0.88),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _buildHeaderIconButton(
                    Icons.refresh_rounded,
                    'Refresh Data',
                    _loadActiveOrders,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // Stats Pill Summary Bar
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  _buildHeaderStatChip(
                    icon: Icons.format_list_numbered_rounded,
                    label: 'Antrian',
                    value: '${_activeOrders.length}',
                    color: AppColors.textInverse,
                  ),
                  _buildHeaderStatChip(
                    icon: Icons.check_circle_outline_rounded,
                    label: 'Siap',
                    value: '$_readyMachineCount',
                    color: const Color(0xFFA7F3D0), // Emerald light
                  ),
                  _buildHeaderStatChip(
                    icon: Icons.sync_rounded,
                    label: 'Berjalan',
                    value: '$_runningMachineCount',
                    color: const Color(0xFFFDE68A), // Amber light
                  ),
                ],
              ),
            ],
          ),
        ),
        Positioned(
          top: -20,
          right: -20,
          child: _bubbleDecoration(100),
        ),
        Positioned(
          top: 60,
          left: 16,
          child: _bubbleDecoration(36),
        ),
        Positioned(
          top: 30,
          right: 70,
          child: _bubbleDecoration(18),
        ),
      ],
    );
  }

  Widget _bubbleDecoration(double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: 0.10),
      ),
    );
  }

  Widget _buildHeaderStatChip({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(
            '$label: ',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppColors.textInverse.withValues(alpha: 0.9),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: AppColors.textInverse,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderIconButton(
    IconData icon,
    String tooltip,
    VoidCallback onTap,
  ) {
    return Container(
      margin: const EdgeInsets.only(left: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.3),
        ),
      ),
      child: IconButton(
        icon: Icon(icon, color: AppColors.textInverse, size: 20),
        tooltip: tooltip,
        onPressed: onTap,
        splashRadius: 22,
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: AppColors.surface,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.textPrimary.withValues(alpha: 0.06),
                    blurRadius: 18,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const Icon(
                Icons.wb_sunny_outlined,
                size: 54,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Mesin Pengering Sedang Istirahat',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Belum ada antrian pengering yang menunggu saat ini.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _loadActiveOrders,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Refresh Data'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.textInverse,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                elevation: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOrderCard(Map<String, dynamic> item) {
    final Order order = item['order'];
    final String orderKey = item['key'];
    final date = _parseOrderDate(order.orderDate);
    final isNew = DateTime.now().difference(date).inHours < 2;

    final bool isProcessing =
        MachineStatusService.instance.isOrderProcessing(orderKey);
    final bool isFailed = MachineStatusService.instance.isOrderFailed(orderKey);

    Color cardBg = AppColors.surface;
    Color borderColor = AppColors.border;

    if (isProcessing) {
      cardBg = AppColors.warningBg;
      borderColor = AppColors.warning.withValues(alpha: 0.4);
    } else if (isFailed) {
      cardBg = AppColors.dangerBg;
      borderColor = AppColors.danger.withValues(alpha: 0.4);
    }

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: AppColors.textPrimary.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: isProcessing ? null : () => _openMachinePicker(item),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Top Row: Avatar + Name + Order ID + Time
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: isNew
                            ? AppColors.primaryBg
                            : AppColors.surfaceAlt,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isNew
                              ? AppColors.primary.withValues(alpha: 0.2)
                              : AppColors.border,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          order.customerName.isNotEmpty
                              ? order.customerName[0].toUpperCase()
                              : '?',
                          style: TextStyle(
                            color: isNew
                                ? AppColors.primaryDark
                                : AppColors.textSecondary,
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  order.customerName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                    color: AppColors.textPrimary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceAlt,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Text(
                                  '#${order.id}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              const Icon(
                                Icons.access_time_rounded,
                                size: 13,
                                color: AppColors.textMuted,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _formatDateTime(date),
                                style: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 10),

                // Middle: Item details
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceAlt,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.border.withValues(alpha: 0.6),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.wb_sunny_outlined,
                        size: 15,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          order.items
                              .where((it) {
                                final name = it.itemName.toLowerCase();
                                return it.machineType == 'pengering' ||
                                    name.contains('kering') ||
                                    name.contains('pengering') ||
                                    name.contains('dry');
                              })
                              .map(
                                (e) =>
                                    '${e.itemName} (${e.machineType ?? 'pengering'}) x${e.quantity}',
                              )
                              .join(', '),
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 10),

                // Bottom Action Bar
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.warningBg,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: AppColors.warning.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Text(
                        order.status.toUpperCase(),
                        style: const TextStyle(
                          color: AppColors.warningDark,
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (isProcessing)
                      Row(
                        children: [
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.warningDark,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Menghubungkan...',
                            style: TextStyle(
                              color: AppColors.warningDark,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      )
                    else if (isFailed)
                      Row(
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            size: 14,
                            color: AppColors.danger,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Gagal - Coba Lagi',
                            style: TextStyle(
                              color: AppColors.danger,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      )
                    else
                      Row(
                        children: [
                          Text(
                            'Pilih Mesin',
                            style: TextStyle(
                              color: AppColors.primaryDark,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.arrow_forward_rounded,
                            size: 15,
                            color: AppColors.primaryDark,
                          ),
                        ],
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
}
