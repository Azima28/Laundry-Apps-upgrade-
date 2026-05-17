import 'package:flutter/material.dart';
import '../../utils/globals.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
// Pastikan import di bawah ini sesuai dengan struktur folder Anda
import '../../transactions/order_repository.dart';
import '../../database/models/order_model.dart';
import '../../database/models/database_helper.dart';
import '../../database/models/machine_model.dart';
import '../../services/notification_service.dart';
import '../../services/machine_status_service.dart';

class PengeringScreen extends StatelessWidget {
  final int items;
  final String title;

  const PengeringScreen({
    Key? key,
    this.items = 5,
    this.title = 'Status Mesin Pengering',
  }) : super(key: key);
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Background sedikit off-white agar card lebih pop-up
      backgroundColor: const Color(0xFFF5F7FA),
      body: PengeringContent(items: items, title: title),
    );
  }
}

class PengeringContent extends StatefulWidget {
  final int items;
  final String title;

  const PengeringContent({
    Key? key,
    this.items = 5,
    this.title = 'Status Mesin Pengering',
  }) : super(key: key);

  @override
  State<PengeringContent> createState() => _PengeringContentState();
}

class _PengeringContentState extends State<PengeringContent> {
  final OrderRepository _orderRepo = OrderRepository();
  final DatabaseHelper _db = DatabaseHelper.instance;
  List<Order> _activeOrders = [];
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
      final items = await _db.getAllMachines(type: 'pengering');
      setState(() => _machines = items);
    } catch (e) {
      setState(() => _machines = []);
    }
  }

  /// Cek apakah semua kuota pengering untuk order ini sudah selesai.
  /// Mengembalikan true jika remaining pengering == 0 setelah menghitung 1 yang baru saja dijalankan.
  Future<bool> _isAllDryingDone(Order order) async {
    final db = await _db.database;
    final dryItems = order.items.where((it) {
      String name = it.itemName.toLowerCase();
      return it.machineType == 'pengering' || name.contains('kering') || name.contains('pengering') || name.contains('dry');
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
    // usedQty sudah termasuk record yang baru saja diinsert sebelum fungsi ini dipanggil
    return usedQty >= totalQty;
  }

  Future<void> _loadActiveOrders() async {
    setState(() => _isLoading = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final userId = prefs.getInt('user_id');
      final orders = await _orderRepo.getAllOrders(userId: userId);

      final List<Order> washingOrders = orders.where((order) {
        final items = order.items;
        // Check if order has any item with machineType 'pengering'
        // Exclude completed orders
        return items.any((item) => item.machineType == 'pengering') &&
            order.status.toLowerCase() != 'completed';
      }).toList();

      washingOrders.sort((a, b) {
        DateTime da = _parseOrderDate(a.orderDate);
        DateTime db = _parseOrderDate(b.orderDate);
        // Sort ascending so the oldest order is at the top
        return da.compareTo(db);
      });

      final List<Order> expandedOrders = [];
      final db = await _db.database;
      for (final order in washingOrders) {
        final dryItems = order.items.where((it) {
          String name = it.itemName.toLowerCase();
          return it.machineType == 'pengering' || name.contains('kering') || name.contains('pengering') || name.contains('dry');
        }).toList();

        if (dryItems.isNotEmpty) {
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
          int remainingQty = (totalQty - usedQty).clamp(0, 999999);
          for (int i = 0; i < remainingQty; i++) {
            expandedOrders.add(order);
          }
        }
      }

      setState(() {
        _activeOrders = expandedOrders;
      });
    } catch (e) {
      setState(() => _activeOrders = []);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _openMachinePicker(Order order) {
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
                child: ValueListenableBuilder<int>(
                  valueListenable: MachineStatusService.instance.updates,
                  builder: (context, _, __) {
                    return ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: _machines.isNotEmpty
                          ? _machines.map((m) {
                              String displayName = m.name;
                              if (displayName.toLowerCase().startsWith(
                                'sensor.',
                              )) {
                                displayName = displayName.substring(7);
                              }
                              return _buildMachineTile(
                                displayName,
                                m.id ?? 0,
                                () => _confirmAndAssign(
                                  order,
                                  m.id ?? 0,
                                  displayName,
                                ),
                              );
                            }).toList()
                          : List.generate(widget.items, (index) {
                              return _buildMachineTile(
                                'Pengering 0${index + 1}',
                                index + 1,
                                () => _confirmAndAssign(
                                  order,
                                  index + 1,
                                  'Pengering 0${index + 1}',
                                ),
                              );
                            }),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMachineTile(String name, int machineId, VoidCallback onTap) {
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
    final normalizedName = normalize(name);

    // Direct match first
    entry = states[name];

    // Try with 'sensor.' prefix
    if (entry == null) {
      entry = states['sensor.' + name];
    }

    // Try normalized match (case-insensitive, space/underscore agnostic)
    if (entry == null) {
      for (final key in states.keys) {
        final normalizedKey = normalize(key);
        if (normalizedKey == normalizedName) {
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

    // LOGIC:
    // 1. status = "unready" → YELLOW + LOCKED
    // 2. status = "ready" + state != "Ready" → RED (off, clickable)
    // 3. status = "ready" + state = "Ready" → GREEN (on)

    final bool isStatusUnready = machineStatus != 'ready';
    final bool isStateReady = state == 'READY';

    Color iconColor;
    bool canClick = false;

    if (isStatusUnready) {
      // Status unready → YELLOW/ORANGE + LOCKED
      iconColor = Colors.orange;
      canClick = false;
    } else if (!isStateReady) {
      // Status ready + State NOT ready (Running, Drying, etc) → RED (on/running)
      iconColor = Colors.red;
      canClick = true; // Can click but will show warning
    } else {
      // Status ready + State ready → GREEN (off, can click to turn on)
      iconColor = Colors.green;
      canClick = true;
    }

    final bool isActivating = service.isActivating(machineId);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: iconColor.withOpacity(0.05),
        border: Border.all(color: iconColor.withOpacity(0.2)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        leading: isActivating
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(Icons.power_settings_new, color: iconColor),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          remain.isNotEmpty ? '$remain - $runState' : runState,
          style: TextStyle(color: iconColor, fontSize: 12),
        ),
        trailing: Icon(Icons.chevron_right, color: primaryColor),
        onTap: (canClick && !isActivating) ? onTap : null,
      ),
    );
  }

  String _sanitizeName(String name) {
    return name.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_').toLowerCase();
  }

  Future<void> _confirmAndAssign(
    Order order,
    int machineId,
    String machineName,
  ) async {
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

      final machineFinalName = machine.name.isNotEmpty ? machine.name : 'Pengering $machineId';

      // Record usage directly
      final now = DateTime.now();
      if (machine.id != null && order.id != null) {
        await _db.recordMachineUsage(
          orderId: order.id!,
          machineId: machine.id!,
          machineName: machineFinalName,
          customerName: order.customerName,
          startedAt: now,
          status: 'Success',
        );
        // Hanya assign jika SEMUA kuota pengering sudah selesai
        if (await _isAllDryingDone(order)) {
          await _db.assignMachineToOrder(order.id!, machine.id!, now);
        }
      }

      if (mounted) await _loadActiveOrders();
      return;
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
      _assignMachine(order, machineId);
    }
  }

  Future<void> _assignMachine(Order order, int machineNumber) async {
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

    // Check bypass mode setting
    final prefs = await SharedPreferences.getInstance();
    final bypassMode = prefs.getBool('bypass_mode') ?? false;

    if (bypassMode) {
      // Bypass mode: skip URL call, directly handle as successful
      // Record usage directly without HTTP call
      final now = DateTime.now();
      final machineName = machine.name.isNotEmpty
          ? machine.name
          : 'Pengering $machineNumber';

      if (machine.id != null && order.id != null) {
        await _db.recordMachineUsage(
          orderId: order.id!,
          machineId: machine.id!,
          machineName: machineName,
          customerName: order.customerName,
          startedAt: now,
          status: 'Success',
        );
        // Hanya assign jika SEMUA kuota pengering sudah selesai
        if (await _isAllDryingDone(order)) {
          await _db.assignMachineToOrder(order.id!, machine.id!, now);
        }
      }

      Globals.showSuccessSnackBar(
        'Mesin $machineName berhasil diasosiasikan (Mode Bypass)!',
      );
      await NotificationService.instance.showNotification(
        title: 'Mesin $machineName',
        body: 'Berhasil diasosiasikan (Mode Bypass)',
      );

      if (mounted) {
        await _loadActiveOrders();
      }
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
      _callMachineEndpoint(endpoint, order, machineNumber, machine);
    } else {
      // Jika tidak ada endpoint URL, langsung anggap berhasil dan lanjutkan (Manual/Simulasi)
      final now = DateTime.now();
      final machineName = machine.name.isNotEmpty ? machine.name : 'Pengering $machineNumber';
      
      if (machine.id != null && order.id != null) {
        await _db.recordMachineUsage(
          orderId: order.id!,
          machineId: machine.id!,
          machineName: machineName,
          customerName: order.customerName,
          startedAt: now,
          status: 'Success',
        );
        // Hanya assign jika SEMUA kuota pengering sudah selesai
        if (await _isAllDryingDone(order)) {
          await _db.assignMachineToOrder(order.id!, machine.id!, now);
        }
      }

      Globals.showSuccessSnackBar('Berhasil diasosiasikan secara manual!');
      if (mounted) {
        await _loadActiveOrders();
      }
    }
  }

  Future<void> _callMachineEndpoint(
    String endpoint,
    Order order,
    int machineId,
    MachineModel machine,
  ) async {
    final service = MachineStatusService.instance;
    final String orderKey = (order.id ?? 0).toString();
    if (service.isActivating(machineId)) return;
    service.setActivating(machineId, true);
    service.setOrderProcessing(orderKey, true);
    try {
      final now = DateTime.now();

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
          // Success case (body 'on' or otherwise)
          service.setOrderProcessing(orderKey, false);
          // Update machine status optimistically to 'unready'
          service.updateMachineStatus(machine.name, 'unready');
          await _db.recordMachineUsage(
            orderId: order.id!,
            machineId: machine.id!,
            machineName: machine.name,
            customerName: order.customerName,
            startedAt: now,
            status: 'Success',
          );

          Globals.showSuccessSnackBar(
            'Mesin ${machine.name} berhasil dinyalakan!',
          );
          if (order.id != null && (machine.id ?? 0) != 0) {
            // Hanya assign jika SEMUA kuota pengering sudah selesai
            if (await _isAllDryingDone(order)) {
              await _db.assignMachineToOrder(order.id!, machine.id!, now);
            }
            if (mounted) {
              await _loadActiveOrders();
            }
          }
          await NotificationService.instance.showNotification(
            title: 'Mesin ${machine.name}',
            body: 'Berhasil dinyalakan',
          );
        }
      } else {
        service.setOrderFailed(orderKey, true);
        Globals.showErrorSnackBar('Gagal: Respon ${resp.statusCode}');
      }
    } catch (e) {
      service.setOrderFailed(orderKey, true);
      Globals.showErrorSnackBar('Error koneksi mesin');
    } finally {
      MachineStatusService.instance.setActivating(
        machine.id ?? machineId,
        false,
      );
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
    return '${dateTime.day}/${dateTime.month} • ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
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
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 100),
                  itemCount: _activeOrders.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 16),
                  itemBuilder: (context, idx) {
                    return _buildOrderCard(_activeOrders[idx]);
                  },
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
                  _buildHeaderIconButton(
                    Icons.settings,
                    () => Navigator.pushNamed(context, '/settings'),
                  ),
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
            'Belum ada antrian pengering saat ini.',
            style: TextStyle(color: Colors.grey[500], fontSize: 14),
          ),
        ],
      ),
    );
  }

  Widget _buildOrderCard(Order order) {
    final date = _parseOrderDate(order.orderDate);
    final isNew = DateTime.now().difference(date).inHours < 2;

    final String orderKey = (order.id ?? 0).toString();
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
          onTap: (isProcessing || isFailed)
              ? null
              : () => _openMachinePicker(order),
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
