import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../utils/globals.dart';
import '../../database/models/order_model.dart';
import '../../database/models/database_helper.dart';
import 'package:intl/intl.dart'; // Tambahkan untuk format mata uang
import '../../services/machine_status_service.dart';

class HistoryMesinCuciPage extends StatefulWidget {
  const HistoryMesinCuciPage({Key? key}) : super(key: key);

  @override
  _HistoryMesinCuciPageState createState() => _HistoryMesinCuciPageState();
}

class _HistoryMesinCuciPageState extends State<HistoryMesinCuciPage>
    with WidgetsBindingObserver {
  // Palet Warna dan Konstanta
  final Color _primaryColor = const Color(0xFF4E80EE);
  final Color _backgroundColor = const Color(0xFFF5F7FA);

  final DatabaseHelper _db = DatabaseHelper.instance;
  List<Map<String, dynamic>> _usageHistory = [];
  List<Map<String, dynamic>> _filtered = [];
  bool _isLoading = true;
  final TextEditingController _searchController = TextEditingController();
  // Date filter & statistics
  DateTime? _startDate;
  DateTime? _endDate;
  bool _showOnlyToday = true;

  Map<String, int> _machineUsageCounts = {};
  int _totalUsageCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadData();
    _searchController.addListener(_applySearch);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      print('DEBUG: App resumed - reloading history data');
      _loadData();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      print('=== DEBUG HISTORY LOAD START ===');
      // Fetch machine usage history
      final usageRecords = await _db.getMachineUsageHistory();
      print('DEBUG: Total usage records from DB: ${usageRecords.length}');
      for (var record in usageRecords) {
        print(
          '  - Record: customer=${record['customer_name']}, machine=${record['machine_name']}, started=${record['started_at']}',
        );
      }

      // Apply date range filter
      List<Map<String, dynamic>> dateFiltered = usageRecords;
      if (_showOnlyToday) {
        final now = DateTime.now();
        print(
          'DEBUG: Filtering for today: ${now.year}-${now.month}-${now.day}',
        );
        dateFiltered = usageRecords.where((record) {
          final startedAt = DateTime.parse(
            record['started_at'] as String,
          ).toLocal();
          final isSameDay =
              startedAt.year == now.year &&
              startedAt.month == now.month &&
              startedAt.day == now.day;
          if (!isSameDay)
            print(
              '  - Skipped: ${record['customer_name']} (${startedAt.toIso8601String()})',
            );
          return isSameDay;
        }).toList();
      } else if (_startDate != null && _endDate != null) {
        final start = DateTime(
          _startDate!.year,
          _startDate!.month,
          _startDate!.day,
        );
        final end = DateTime(
          _endDate!.year,
          _endDate!.month,
          _endDate!.day,
          23,
          59,
          59,
          999,
        );
        dateFiltered = usageRecords.where((record) {
          final startedAt = DateTime.parse(
            record['started_at'] as String,
          ).toLocal();
          final afterOrEqualStart =
              startedAt.isAtSameMomentAs(start) || startedAt.isAfter(start);
          final beforeOrEqualEnd =
              startedAt.isAtSameMomentAs(end) || startedAt.isBefore(end);
          return afterOrEqualStart && beforeOrEqualEnd;
        }).toList();
      }

      print('DEBUG: Final filtered records: ${dateFiltered.length}');
      for (var record in dateFiltered) {
        print('  - ${record['customer_name']} - ${record['machine_name']}');
      }
      print('=== DEBUG HISTORY LOAD END ===');

      setState(() {
        _usageHistory = dateFiltered;
        _filtered = dateFiltered;
        _isLoading = false;
      });
      _calculateStatistics();
    } catch (e, st) {
      print('ERROR in _loadData: $e\n$st');
      setState(() {
        _usageHistory = [];
        _isLoading = false;
      });
    }
  }

  void _applySearch() {
    final q = _searchController.text.toLowerCase();
    setState(() {
      if (q.isEmpty) {
        _filtered = _usageHistory;
      } else {
        _filtered = _usageHistory.where((record) {
          final customerName = (record['customer_name'] as String? ?? '')
              .toLowerCase();
          final machineName = (record['machine_name'] as String? ?? '')
              .toLowerCase();
          return customerName.contains(q) || machineName.contains(q);
        }).toList();
      }
    });
  }

  void _calculateStatistics() {
    _machineUsageCounts.clear();
    _totalUsageCount = _filtered.length;

    for (var record in _filtered) {
      final machineName =
          record['machine_name'] as String? ?? 'Mesin Tak Dikenal';
      _machineUsageCounts[machineName] =
          (_machineUsageCounts[machineName] ?? 0) + 1;
    }
  }

  Future<void> _selectDateRange(BuildContext context) async {
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
      initialDateRange: _startDate != null && _endDate != null
          ? DateTimeRange(start: _startDate!, end: _endDate!)
          : DateTimeRange(start: DateTime.now(), end: DateTime.now()),
    );

    if (picked != null) {
      setState(() {
        _startDate = picked.start;
        _endDate = picked.end;
        _showOnlyToday = false;
      });
      await _loadData();
    }
  }

  void _toggleTodayFilter() {
    setState(() {
      _showOnlyToday = !_showOnlyToday;
      if (_showOnlyToday) {
        _startDate = null;
        _endDate = null;
      }
    });
    _loadData();
  }

  void _showStatistics() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Statistik Penggunaan',
          style: TextStyle(fontWeight: FontWeight.bold, color: _primaryColor),
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Total Penggunaan: $_totalUsageCount kali',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                  color: _primaryColor,
                ),
              ),
              const Divider(height: 20),
              Text(
                'Detail per Mesin:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              ...(_machineUsageCounts.keys.toList()..sort()).map((machineName) {
                final count = _machineUsageCounts[machineName] ?? 0;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        machineName,
                        style: TextStyle(fontWeight: FontWeight.w500),
                      ),
                      Text(
                        '$count kali',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: _primaryColor,
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('Tutup', style: TextStyle(color: _primaryColor)),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime dt) {
    return DateFormat('dd MMM yyyy, HH:mm').format(dt);
  }

  void _showDetails(Map<String, dynamic> record) async {
    final orderId = record['order_id'] as int?;
    if (orderId == null) return;

    // Show loading indicator
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const Center(child: CircularProgressIndicator()),
    );

    final Order? order = await _db.getOrder(orderId);
    Navigator.pop(context); // Close loading

    if (order == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Detail pesanan tidak ditemukan')),
      );
      return;
    }

    final startedAt = DateTime.parse(record['started_at'] as String);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Detail Log Mesin Cuci',
          style: TextStyle(fontWeight: FontWeight.bold, color: _primaryColor),
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildDetailRow(
                label: 'Nama Pelanggan',
                value: order.customerName,
                isBold: true,
              ),
              _buildDetailRow(
                label: 'Tanggal Pesanan',
                value: _formatDate(order.orderDate),
              ),
              const Divider(height: 20),
              _buildDetailRow(
                label: 'Mesin Digunakan',
                value: record['machine_name'] ?? '-',
              ),
              _buildDetailRow(
                label: 'Waktu Mulai Cuci',
                value: _formatDate(startedAt),
              ),
              _buildDetailRow(
                label: 'Status Pesanan',
                value: order.status,
                color: order.status == 'Selesai' ? Colors.green : Colors.orange,
              ),
              _buildDetailRow(
                label: 'Total Biaya',
                value: _formatCurrency(order.totalAmount.toDouble()),
                color: Colors.green,
                isBold: true,
              ),
              const Divider(height: 20),
              _buildDetailRow(
                label: 'Status Aktivasi',
                value: record['status'] ?? 'Success',
                color: _getStatusColor(record['status']),
                isBold: true,
              ),
              if (record['error_message'] != null)
                _buildDetailRow(
                  label: 'Detail Error',
                  value: record['error_message'],
                  color: Colors.red,
                ),

              const Divider(height: 20),
              Text(
                'Item Laundry:',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 8),
              ...order.items
                  .map(
                    (it) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text('${it.quantity}x ${it.itemName}'),
                          ),
                          Text(
                            _formatCurrency(it.price * it.quantity.toDouble()),
                            style: TextStyle(fontWeight: FontWeight.w500),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Tutup', style: TextStyle(color: _primaryColor)),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow({
    required String label,
    required String value,
    Color color = Colors.black87,
    bool isBold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(label, style: TextStyle(color: Colors.grey[600])),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatCurrency(double amount) {
    final format = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp',
      decimalDigits: 0,
    );
    return format.format(amount).replaceAll(',', '.');
  }

  Color _getStatusColor(String? status) {
    switch (status) {
      case 'Success':
        return Colors.green;
      case 'Failed':
        return Colors.red;
      case 'Sended':
        return Colors.blue;
      default:
        return Colors.green;
    }
  }

  Future<void> _retryActivation(Map<String, dynamic> record) async {
    final int? machineId = record['machine_id'] as int?;
    final int? orderId = record['order_id'] as int?;
    if (machineId == null || orderId == null) return;

    final machine = await _db.getMachine(machineId);
    final order = await _db.getOrder(orderId);
    if (machine == null || order == null) {
      Globals.showErrorSnackBar('Data mesin atau pesanan tidak ditemukan');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Konfirmasi'),
        content: Text('Coba nyalakan kembali ${machine.name}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Coba Lagi'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    // Show loading dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const Center(child: CircularProgressIndicator()),
    );

    try {
      String endpoint = '';

      // Try to get dynamic URL from service first
      final states = MachineStatusService.instance.states;
      final entry = states[machine.name] ?? states[machine.key];
      if (entry != null &&
          entry['url'] != null &&
          entry['url'].toString().isNotEmpty) {
        endpoint = entry['url'].toString();
      } else {
        endpoint = machine.url;
      }

      final String sanitizedName = order.customerName
          .replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')
          .toLowerCase();

      String fullUrl = endpoint;
      if (fullUrl.endsWith('/on')) {
        fullUrl = '$fullUrl/$sanitizedName';
      } else if (!fullUrl.contains('/on')) {
        fullUrl = fullUrl.endsWith('/')
            ? '${fullUrl}on/$sanitizedName'
            : '$fullUrl/on/$sanitizedName';
      }

      final resp = await http
          .get(Uri.parse(fullUrl))
          .timeout(const Duration(seconds: 15));

      Navigator.pop(context); // Close loading dialog

      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        await _db.updateMachineUsageStatus(
          historyId: record['id'] as int,
          status: 'Success',
          errorMessage: null,
        );
        Globals.showSuccessSnackBar(
          'Mesin ${machine.name} berhasil dinyalakan (Retry)!',
        );
        _loadData(); // Refresh history
      } else {
        await _db.updateMachineUsageStatus(
          historyId: record['id'] as int,
          status: 'Failed',
          errorMessage: 'Retry Failed: HTTP ${resp.statusCode}',
        );
        Globals.showErrorSnackBar('Gagal (Retry): Respon ${resp.statusCode}');
      }
    } catch (e) {
      Navigator.pop(context); // Close loading dialog
      await _db.updateMachineUsageStatus(
        historyId: record['id'] as int,
        status: 'Failed',
        errorMessage: 'Retry Error: $e',
      );
      Globals.showErrorSnackBar('Error koneksi mesin (Retry)');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _backgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
        ),
        iconTheme: IconThemeData(color: _primaryColor),
        title: Text(
          'Log Mesin Cuci',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black),
        ),
        actions: [
          TextButton.icon(
            icon: Icon(
              Icons.today,
              color: _showOnlyToday ? Colors.white : Colors.grey,
            ),
            label: Text(
              'Hari Ini',
              style: TextStyle(
                color: _showOnlyToday ? Colors.white : Colors.grey,
              ),
            ),
            onPressed: _toggleTodayFilter,
            style: TextButton.styleFrom(
              backgroundColor: _showOnlyToday ? _primaryColor : Colors.black26,
              padding: EdgeInsets.symmetric(horizontal: 12),
            ),
          ),
          IconButton(
            icon: Icon(Icons.date_range, color: _primaryColor),
            onPressed: () => _selectDateRange(context),
          ),
          IconButton(
            icon: Icon(Icons.analytics_outlined, color: _primaryColor),
            onPressed: _showStatistics,
          ),
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: _primaryColor),
            onPressed: _loadData,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                prefixIcon: Icon(Icons.search, color: _primaryColor),
                hintText: 'Cari nama pelanggan atau item laundry...',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide(color: _primaryColor, width: 2),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 15,
                  horizontal: 20,
                ),
                fillColor: Colors.white,
                filled: true,
              ),
            ),
          ),
          Expanded(
            child: _isLoading
                ? Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(_primaryColor),
                    ),
                  )
                : _filtered.isEmpty
                ? Center(
                    child: Text(
                      'Belum ada riwayat penggunaan mesin cuci.',
                      style: TextStyle(color: Colors.grey[600], fontSize: 16),
                      textAlign: TextAlign.center,
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.only(
                      left: 16,
                      right: 16,
                      bottom: 20,
                    ),
                    itemCount: _filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (ctx, idx) {
                      final record = _filtered[idx];
                      return _buildMachineUsageCard(record);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildMachineUsageCard(Map<String, dynamic> record) {
    final startedAt = DateTime.parse(record['started_at'] as String);
    final machineNameDisplay =
        record['machine_name'] as String? ?? 'Mesin Tidak Diketahui';
    final customerName =
        record['customer_name'] as String? ?? 'Pelanggan Tidak Diketahui';

    return InkWell(
      onTap: () => _showDetails(record),
      borderRadius: BorderRadius.circular(15),
      child: Card(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        elevation: 3,
        shadowColor: _primaryColor.withOpacity(0.1),
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.local_laundry_service_rounded,
                        size: 20,
                        color: _primaryColor,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        machineNameDisplay,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: _primaryColor,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    _formatDate(startedAt),
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                ],
              ),
              const Divider(height: 15),
              Text(
                customerName,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'ID Pesanan: #${record['order_id']}',
                    style: TextStyle(color: Colors.grey[500], fontSize: 13),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _getStatusColor(record['status']).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      record['status'] ?? 'Success',
                      style: TextStyle(
                        color: _getStatusColor(record['status']),
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              if (record['status'] == 'Failed')
                Padding(
                  padding: const EdgeInsets.only(top: 12.0),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => _retryActivation(record),
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Coba Nyalakan Lagi'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red,
                        side: const BorderSide(color: Colors.red),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
