import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'dart:async';
import '../../services/machine_status_service.dart';
// Pastikan import di bawah ini sesuai dengan struktur folder Anda
import '../../transactions/order_repository.dart';
import '../../utils/globals.dart';
import '../../database/models/order_model.dart';
import '../../database/models/database_helper.dart';
import '../../database/models/machine_model.dart';
import '../../services/notification_service.dart';

class CuciScreen extends StatelessWidget {
  final int items;
  final String title;

  const CuciScreen({Key? key, this.items = 5, this.title = 'Status Mesin Cuci'})
    : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Background sedikit off-white agar card lebih pop-up
      backgroundColor: const Color(0xFFF5F7FA),
      body: CuciContent(items: items, title: title),
    );
  }
}

class CuciContent extends StatefulWidget {
  final int items;
  final String title;

  const CuciContent({
    Key? key,
    this.items = 5,
    this.title = 'Status Mesin Cuci',
  }) : super(key: key);

  @override
  State<CuciContent> createState() => _CuciContentState();
}

class _CuciContentState extends State<CuciContent> {
  final OrderRepository _orderRepo = OrderRepository();
  final DatabaseHelper _db = DatabaseHelper.instance;
  List<Map<String, dynamic>> _activeOrders = [];
  List<MachineModel> _machines = [];
  bool _isLoading = true;
  // Global activation tracking via MachineStatusService

  // Palet Warna Friendly
  final Color primaryColor = const Color(0xFF4E80EE); // Biru yang lebih cerah
  final Color secondaryColor = const Color(0xFF7CA0F3);
  final Color accentColor = const Color(
    0xFFFF9F43,
  ); // Oranye soft untuk highlight

  @override
  void initState() {
    super.initState();
    _loadActiveOrders();
    _loadMachines();
    // listen for global updates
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
      // Pastikan type 'cuci' sesuai dengan data di DB Anda
      final items = await _db.getAllMachines(type: 'cuci');
      final ordered = await _applySavedOrder(items);
      setState(() => _machines = ordered);
    } catch (e) {
      // Handle error loading machines
      setState(() => _machines = []);
    }
  }

  Future<List<MachineModel>> _applySavedOrder(List<MachineModel> items) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final order = prefs.getStringList('machines_order_cuci') ?? [];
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
    setState(() => _isLoading = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final userId = prefs.getInt('user_id');
      // Ambil semua pesanan
      final orders = await _orderRepo.getAllOrders(userId: userId);

      final List<Order> washingOrders = orders.where((order) {
        final items = order.items;
        // Cek jika pesanan memiliki item dengan tipe mesin 'cuci' dan belum Selesai
        // TIDAK pakai filter assignedMachineId karena field ini bisa diset oleh pengering
        // Visibilitas ditentukan oleh remainingQty di bawah
        return items.any((item) => item.machineType == 'cuci') &&
            order.status.toLowerCase() != 'completed';
      }).toList();

      washingOrders.sort((a, b) {
        DateTime da = _parseOrderDate(a.orderDate);
        DateTime db = _parseOrderDate(b.orderDate);
        // Sort ascending so the oldest order is at the top (antrian)
        return da.compareTo(db);
      });

      // Expand orders: menampilkan qty berdasarkan sisa yang belum di-run
      final List<Map<String, dynamic>> expanded = [];
      final db = await _db.database; // Get database instance
      for (final order in washingOrders) {
        final washingItems = order.items.where((it) => it.machineType == 'cuci').toList();

        if (washingItems.isEmpty) {
          // Kasus fallback jika ada order cuci tanpa machineType 'cuci'
          expanded.add({'order': order, 'key': "${order.id}_0"});
        } else {
          // Hitung total qty dan yang sudah di-run
          int totalQty = washingItems.fold<int>(0, (s, it) => s + it.quantity);
          print('DEBUG CUCI: totalQty=$totalQty, itemNames=${washingItems.map((e) => e.itemName).toList()}');

          final usageResult = await db.rawQuery(
            '''
            SELECT COUNT(*) as cnt 
            FROM machine_usage_history muh 
            LEFT JOIN machines m ON muh.machine_id = m.id
            WHERE muh.order_id = ? AND muh.status = 'Success' AND (m.machine_type = 'cuci' OR muh.machine_name LIKE '%cuci%' OR muh.machine_name LIKE '%wash%')
            ''',
            [order.id],
          );
          int usedQty = usageResult.isNotEmpty
              ? (usageResult[0]['cnt'] as int)
              : 0;
          int remainingQty = (totalQty - usedQty).clamp(0, 999999);

          // Tambahkan order ke expanded list sesuai remaining quantity
          for (int i = 0; i < remainingQty; i++) {
            expanded.add({'order': order, 'key': "${order.id}_$i"});
          }
        }
      }

      setState(() {
        _activeOrders = expanded;
      });
    } catch (e) {
      // Handle error loading orders
      setState(() => _activeOrders = []);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _openMachinePicker(Map<String, dynamic> item) {
    final Order order = item['order'];
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.only(top: 12, bottom: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag Handle
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24.0,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: primaryColor.withOpacity(0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.local_laundry_service,
                        color: primaryColor,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Pilih Mesin',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.grey[600],
                            ),
                          ),
                          Text(
                            order.customerName,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 30),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: ValueListenableBuilder<int>(
                    valueListenable: MachineStatusService.instance.updates,
                    builder: (context, _, __) {
                      return _buildMachineGrid(
                        item,
                      ); // Pastikan menggunakan ini
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // Widget baru untuk menampilkan mesin dalam bentuk grid
  Widget _buildMachineGrid(Map<String, dynamic> item) {
    // Tentukan list mesin yang akan ditampilkan: menggunakan data DB atau fallback
    final List<MachineModel> displayMachines = _machines.isNotEmpty
        ? _machines
        : List.generate(
            widget.items,
            (index) => MachineModel(
              id: index + 1,
              name: 'Cuci 0${index + 1}',
              url: '',
              key: '',
              createdAt: DateTime.now(),
            ),
          );

    return GridView.builder(
      shrinkWrap: true,
      // Penting: nonaktifkan scrolling GridView agar bottom sheet yang scroll
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3, // 3 kolom
        childAspectRatio: 1.0, // Rasio 1:1 untuk kotak
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: displayMachines.length,
      itemBuilder: (context, index) {
        final machine = displayMachines[index];
        String displayName = (machine.key.isNotEmpty)
            ? machine.key
            : machine.name;
        // Remove 'sensor.' prefix if present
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

  // Widget kotak mesin cuci (pengganti ListTile)
  // Deprecated: use _buildMachineBoxFromModel which includes live status

  Widget _buildMachineBoxFromModel(
    MachineModel machine,
    String displayName,
    VoidCallback onTap,
  ) {
    final service = MachineStatusService.instance;
    final states = service.states;

    // Normalize function: lowercase, replace spaces with underscores, remove 'sensor.' prefix
    String normalize(String s) {
      String result = s.toLowerCase().replaceAll(' ', '_');
      if (result.startsWith('sensor.')) {
        result = result.substring(7); // Remove 'sensor.' prefix
      }
      return result;
    }

    // Try multiple matching strategies
    dynamic entry;
    final normalizedName = normalize(machine.name);
    final normalizedDisplay = normalize(displayName);

    // Direct match first
    entry = states[machine.name] ?? states[displayName];

    // Try with 'sensor.' prefix
    if (entry == null) {
      entry =
          states['sensor.' + machine.name] ?? states['sensor.' + displayName];
    }

    // Try normalized match (case-insensitive, space/underscore agnostic, sensor. prefix agnostic)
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

    String state = 'READY'; // Default to READY (red/off) if not found
    String runState = 'Idle';
    String machineStatus = 'ready';
    String remain = '';

    if (entry != null) {
      state = (entry['state'] ?? 'Ready').toString().toUpperCase();
      runState = (entry['run_state'] ?? 'Idle').toString();
      machineStatus = (entry['status'] ?? 'ready').toString().toLowerCase();
      remain = (entry['remain_time'] ?? '').toString();
    }

    // DEBUG: Print to check if data is being read correctly
    print(
      'DEBUG: Machine "${machine.name}" / "$displayName" -> entry: ${entry != null ? "FOUND" : "NOT FOUND"}, status: $machineStatus',
    );

    final int minutes = _parseRemainMinutes(remain);

    // LOGIC:
    // 1. status = "unready" → YELLOW + LOCKED
    // 2. status = "ready" + state != "Ready" → RED (off, clickable)
    // 3. status = "ready" + state = "Ready" → GREEN (on)

    final bool isStatusUnready = machineStatus != 'ready';
    final bool isStateReady = state == 'READY';

    // Color logic
    Color iconColor;
    Color bg;
    Color border;
    bool canClick = false;

    if (isStatusUnready) {
      // Status unready → YELLOW/ORANGE + LOCKED
      iconColor = Colors.orange;
      bg = Colors.orange.withOpacity(0.12);
      border = Colors.orange.withOpacity(0.4);
      canClick = false;
    } else if (!isStateReady) {
      // Status ready + State NOT ready (Running, Washing, etc) → RED (on/running)
      iconColor = Colors.red;
      bg = Colors.red.withOpacity(0.10);
      border = Colors.red.withOpacity(0.4);
      canClick = true; // Can click but will show warning
    } else {
      // Status ready + State ready → GREEN (off, can click to turn on)
      iconColor = Colors.green;
      bg = Colors.green.withOpacity(0.12);
      border = Colors.green.withOpacity(0.4);
      canClick = true;
    }

    final bool isActivating = service.isActivating(machine.id ?? 0);

    return InkWell(
      onTap: (canClick && !isActivating) ? onTap : null,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border, width: 1.5),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isActivating)
              Padding(
                padding: const EdgeInsets.only(bottom: 8.0),
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(iconColor),
                  ),
                ),
              )
            else
              Icon(Icons.local_laundry_service, size: 34, color: iconColor),
            const SizedBox(height: 8),
            Text(
              displayName,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              minutes > 0 ? '${minutes}m - $runState' : runState,
              style: TextStyle(
                fontSize: 12,
                color: iconColor,
                fontWeight: FontWeight.w600,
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

  // Widget _buildMachineTile yang lama dihapus.

  String _sanitizeName(String name) {
    return name.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_').toLowerCase();
  }

  Future<void> _confirmAndAssign(
    Map<String, dynamic> item,
    int machineId,
    String machineName,
  ) async {
    final Order order = item['order'];

    // Check bypass mode: skip all dialogs and delays
    final prefs = await SharedPreferences.getInstance();
    final bypassMode = prefs.getBool('bypass_mode') ?? false;

    if (bypassMode) {
      if (!mounted) return;
      Navigator.of(context).pop(); // Close bottom sheet

      final machine = _machines.firstWhere(
        (m) => (m.id ?? 0) == machineId,
        orElse: () => MachineModel(
          id: machineId, name: machineName, url: '', key: '', createdAt: DateTime.now(),
        ),
      );

      await _handleSuccessfulStart(order, machineId, machine, simulated: true);
      return;
    }

    // Check if machine is currently running
    final service = MachineStatusService.instance;
    final states = service.states;

    // Normalize function for matching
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

    // Show warning if machine is running
    if (isRunning) {
      final proceedAnyway = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 28),
              const SizedBox(width: 8),
              const Text('Peringatan'),
            ],
          ),
          content: Text(
            'Mesin "$machineName" sedang dalam status "$state".\n\nApakah Anda yakin ingin menjalankan mesin ini?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Batal', style: TextStyle(color: Colors.grey[600])),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text(
                'Tetap Jalankan',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      );

      if (proceedAnyway != true) return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Konfirmasi'),
        content: Text(
          'Jalankan $machineName untuk pesanan ${order.customerName}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Batal', style: TextStyle(color: Colors.grey[600])),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Jalankan',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      if (!mounted) return; // Check mounted before using context
      Navigator.of(context).pop(); // Close bottom sheet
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
      // Fallback jika mesin tidak ditemukan (misal menggunakan mock data)
      orElse: () => MachineModel(
        id: machineNumber,
        name: 'Cuci $machineNumber',
        url: '',
        key: '',
        createdAt: DateTime.now(),
      ),
    );

    // Check bypass mode setting
    final prefs = await SharedPreferences.getInstance();
    final bypassMode = prefs.getBool('bypass_mode') ?? false;

    if (bypassMode) {
      // Bypass mode: skip URL call, directly handle as successful
      await _handleSuccessfulStart(
        order,
        machine.id!,
        machine,
        simulated: true,
      );
      return;
    }

    // Cek apakah mesin memiliki URL untuk dipanggil (integrasi IoT)
    String endpoint = '';

    // Prefer URL from JSON status if available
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
      // Tambahkan nama customer ke endpoint /on
      final sanitizedName = _sanitizeName(order.customerName);
      if (endpoint.endsWith('/on')) {
        endpoint = '$endpoint/$sanitizedName';
      } else if (!endpoint.contains('/on')) {
        // Jika belum ada /on, tambahkan /on/nama
        endpoint = endpoint.endsWith('/')
            ? '${endpoint}on/$sanitizedName'
            : '$endpoint/on/$sanitizedName';
      }

      print(
        'Calling machine endpoint: $endpoint',
      ); // Debug log for verification
      _callMachineEndpoint(endpoint, item, machineNumber, machine);
    } else {
      // Jika tidak ada endpoint URL, langsung anggap berhasil dan lanjutkan
      _handleSuccessfulStart(order, machine.id!, machine, simulated: true);
    }
  }

  Future<void> _persistAssignment(Order order, int machineId) async {
    try {
      if (order.id != null && machineId != 0) {
        print('=== DEBUG PERSIST ASSIGNMENT START ===');
        print('Order ID: ${order.id}, Machine ID: $machineId');

        // Simple approach: just update the three fields needed
        final now = DateTime.now();
        print(
          'Updating order with: status=Proses, assignedMachineId=$machineId, machineStartedAt=$now',
        );

        // Handle partial assignment: if order has multiple washing units, only consume one unit
        final washingItems = order.items.where((it) => it.machineType == 'cuci').toList();

        String machineName;
        final machine = await _db.getMachine(machineId);
        machineName = machine?.name ?? 'Cuci $machineId';

        // Do NOT modify original order or order_items: only record machine usage history.
        await _db.recordMachineUsage(
          orderId: order.id!,
          machineId: machineId,
          machineName: machineName,
          customerName: order.customerName,
          startedAt: now,
        );

        print('Recorded machine usage in history (no changes to order items)');
        if (mounted) {
          await _loadActiveOrders();
          print('Reloaded active orders');
        }
        print('=== DEBUG PERSIST ASSIGNMENT END ===');
      }
    } catch (e, st) {
      Globals.showErrorSnackBar('Gagal menyimpan status ke database: $e');
      print('Error in _persistAssignment: $e\n$st');
    }
  }

  // Handle a successful machine start: consume one washing unit, record history,
  // and assign the order only if no washing units remain.
  Future<void> _handleSuccessfulStart(
    Order order,
    int machineId,
    MachineModel machine, {
    bool simulated = false,
    int? historyId,
  }) async {
    final now = DateTime.now();
    try {
      // Reload the latest order from DB to get current order_items
      final dbOrder = order.id != null ? await _db.getOrder(order.id!) : null;

      // Count how many washing units have been run from machine_usage_history
      int totalWashingQty = 0;
      int usedWashingQty = 0;
      if (dbOrder != null) {
        totalWashingQty = dbOrder.items
            .where((it) => it.machineType == 'cuci')
            .fold<int>(0, (s, it) => s + it.quantity);
        // Count how many have been recorded in machine_usage_history with status 'Success'
        final db = await _db.database; // Get database instance
        final usageCount = await db.rawQuery(
          '''
          SELECT COUNT(*) as cnt 
          FROM machine_usage_history muh 
          LEFT JOIN machines m ON muh.machine_id = m.id
          WHERE muh.order_id = ? AND muh.status = 'Success' AND (m.machine_type = 'cuci' OR muh.machine_name LIKE '%cuci%' OR muh.machine_name LIKE '%wash%')
          ''',
          [order.id],
        );
        usedWashingQty = usageCount.isNotEmpty
            ? (usageCount[0]['cnt'] as int)
            : 0;
      }
      int remainingWashingQty = (totalWashingQty - usedWashingQty - 1).clamp(
        0,
        999999,
      );

      // Record usage history
      final machineName =
          (await _db.getMachine(machineId))?.name ?? 'Cuci $machineId';

      if (historyId != null) {
        // Update existing record from 'Sended' to 'Success'
        await _db.updateMachineUsageStatus(
          historyId: historyId,
          status: 'Success',
        );
      } else {
        // Create new record (for simulated or direct calls)
        await _db.recordMachineUsage(
          orderId: order.id!,
          machineId: machineId,
          machineName: machineName,
          customerName: order.customerName,
          startedAt: now,
          status: 'Success',
        );
      }

      // If after consuming there's no washing left, mark order assigned/status
      if (remainingWashingQty == 0) {
        await _db.updateOrderMachineAssignment(order.id!, machineId, now);
      }

      // Reload UI only if mounted
      if (mounted) {
        await _loadActiveOrders();
      }

      Globals.showSuccessSnackBar(
        simulated
            ? 'Mesin ${machine.name} berhasil diasosiasikan (Simulasi)!'
            : 'Mesin ${machine.name} berhasil dinyalakan!',
      );
      // Always show notification as well, regardless of mounted state
      await NotificationService.instance.showNotification(
        title: 'Mesin ${machine.name}',
        body: simulated
            ? 'Berhasil diasosiasikan (Simulasi)'
            : 'Berhasil dinyalakan',
      );
    } catch (e, st) {
      // Show error only when mounted
      Globals.showErrorSnackBar('Gagal menyelesaikan proses mesin: $e');
      print('Error in _handleSuccessfulStart: $e\n$st');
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
          // 'on' response
          service.setOrderProcessing(orderKey, false);
          // Update machine status optimistically to 'unready'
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

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Modern Header with Bubbles
        _buildModernHeader(context),

        // List Content
        Expanded(
          child: _isLoading
              ? Center(child: CircularProgressIndicator(color: primaryColor))
              : _activeOrders.isEmpty
              ? _buildEmptyState()
              : RefreshIndicator(
                  // Tambahkan RefreshIndicator
                  onRefresh: _loadActiveOrders,
                  color: primaryColor,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 100),
                    itemCount: _activeOrders.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 16),
                    itemBuilder: (context, idx) {
                      return _buildOrderCard(_activeOrders[idx]);
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildModernHeader(BuildContext context) {
    return Stack(
      children: [
        Container(
          padding: const EdgeInsets.only(
            top: 60,
            left: 24,
            right: 24,
            bottom: 40,
          ),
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
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Pantau antrian & mesin',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.9),
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Ganti /settings dengan _loadActiveOrders untuk refresh manual jika perlu
                  _buildHeaderIconButton(Icons.refresh, _loadActiveOrders),
                ],
              ),
            ],
          ),
        ),
        // Decorative Bubbles (Visual Interest)
        Positioned(top: -20, right: -20, child: _bubbleDecoration(100)),
        Positioned(top: 80, left: 20, child: _bubbleDecoration(40)),
        Positioned(top: 40, right: 80, child: _bubbleDecoration(20)),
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

  Widget _buildHeaderIconButton(IconData icon, VoidCallback onTap) {
    return Container(
      margin: const EdgeInsets.only(left: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: IconButton(
        icon: Icon(icon, color: Colors.white, size: 22),
        onPressed: onTap,
        splashRadius: 24,
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 20),
              ],
            ),
            child: Icon(
              Icons.local_laundry_service_outlined,
              size: 60,
              color: Colors.grey[300],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Mesin sedang istirahat',
            style: TextStyle(
              color: Colors.grey[800],
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Belum ada antrian cuci saat ini.',
            style: TextStyle(color: Colors.grey[500], fontSize: 14),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: _loadActiveOrders,
            icon: const Icon(Icons.refresh, color: Colors.white),
            label: const Text(
              'Refresh Data',
              style: TextStyle(color: Colors.white),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrderCard(Map<String, dynamic> item) {
    final Order order = item['order'];
    final String orderKey = item['key'];
    final date = _parseOrderDate(order.orderDate);
    final isNew = DateTime.now().difference(date).inHours < 2;

    final bool isProcessing = MachineStatusService.instance.isOrderProcessing(
      orderKey,
    );
    final bool isFailed = MachineStatusService.instance.isOrderFailed(orderKey);

    Color cardColor = Colors.white;
    if (isProcessing) {
      cardColor = Colors.yellow.shade100;
    } else if (isFailed) {
      cardColor = Colors.red.shade100;
    }

    return Container(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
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
          borderRadius: BorderRadius.circular(20),
          onTap: isProcessing ? null : () => _openMachinePicker(item),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    // Avatar Initials
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: isNew
                            ? primaryColor.withOpacity(0.1)
                            : Colors.grey[100],
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Center(
                        child: Text(
                          order.customerName.isNotEmpty
                              ? order.customerName[0].toUpperCase()
                              : '?',
                          style: TextStyle(
                            color: isNew ? primaryColor : Colors.grey[600],
                            fontWeight: FontWeight.bold,
                            fontSize: 20,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    // Info
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${order.customerName} (#${order.id})',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Icon(
                                Icons.scale,
                                size: 14,
                                color: Colors.grey[500],
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${order.items.map((e) => "${e.itemName}(${e.machineType ?? 'none'}) x${e.quantity}").join(', ')}',
                                style: TextStyle(
                                  color: Colors.grey[600],
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.access_time,
                                    size: 14,
                                    color: Colors.grey[500],
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _formatDateTime(date),
                                    style: TextStyle(
                                      color: Colors.grey[500],
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Action Bar
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.orange.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        order.status.toUpperCase(),
                        style: const TextStyle(
                          color: Colors.orange,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Text(
                          'Pilih Mesin',
                          style: TextStyle(
                            color: primaryColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 16,
                          color: primaryColor,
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
