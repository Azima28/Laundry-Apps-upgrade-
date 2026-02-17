import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class MachineStatusService {
  MachineStatusService._init();
  static final MachineStatusService instance = MachineStatusService._init();

  Timer? _timer;
  String _baseUrl = 'http://azima.local:5001/';
  final Map<String, dynamic> _states = {};
  final ValueNotifier<int> _notifier = ValueNotifier<int>(0);
  bool _hasFetchedOnce = false;
  bool _lastFetchFailed = false;
  final Set<int> _activatingIds = {};
  final Set<String> _processingOrderKeys = {};
  final Set<String> _failedOrderKeys = {};

  ValueListenable<int> get updates => _notifier;

  Map<String, dynamic> get states => _states;
  bool get hasFetchedOnce => _hasFetchedOnce;
  bool get lastFetchFailed => _lastFetchFailed;
  Set<int> get activatingIds => _activatingIds;
  Set<String> get processingOrderKeys => _processingOrderKeys;
  Set<String> get failedOrderKeys => _failedOrderKeys;

  bool isActivating(int machineId) => _activatingIds.contains(machineId);
  bool isOrderProcessing(String orderKey) =>
      _processingOrderKeys.contains(orderKey);
  bool isOrderFailed(String orderKey) => _failedOrderKeys.contains(orderKey);

  void setActivating(int machineId, bool activating) {
    if (activating) {
      _activatingIds.add(machineId);
    } else {
      _activatingIds.remove(machineId);
    }
    _notifier.value++; // Trigger UI update
  }

  void setOrderProcessing(String orderKey, bool processing) {
    if (processing) {
      _processingOrderKeys.add(orderKey);
      _failedOrderKeys.remove(orderKey); // Clear failure if re-trying
    } else {
      _processingOrderKeys.remove(orderKey);
    }
    _notifier.value++;
  }

  void setOrderFailed(String orderKey, bool failed) {
    if (failed) {
      _failedOrderKeys.add(orderKey);
      _processingOrderKeys.remove(orderKey);
    } else {
      _failedOrderKeys.remove(orderKey);
    }
    _notifier.value++;
  }

  void updateMachineStatus(String machineName, String status) {
    final entry = _states[machineName] ?? {};
    final newEntry = Map<String, dynamic>.from(entry is Map ? entry : {});
    newEntry['status'] = status;
    // Optimistically set state to 'on' if we are making it unready
    if (status.toLowerCase() == 'unready') {
      newEntry['state'] = 'on';
    }
    _states[machineName] = newEntry;
    _states['sensor.' + machineName] = newEntry;
    _notifier.value++;
  }

  Future<void> start() async {
    if (_timer != null) return;
    final prefs = await SharedPreferences.getInstance();
    _baseUrl = prefs.getString('machines_base_url') ?? _baseUrl;
    await _fetch();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _fetch());
  }

  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> setBaseUrl(String url) async {
    _baseUrl = url;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('machines_base_url', url);
    await _fetch();
  }

  Future<void> _fetch() async {
    try {
      final uri = Uri.parse(_baseUrl);
      final resp = await http.get(uri).timeout(const Duration(seconds: 6));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final Map<String, dynamic> data =
            json.decode(resp.body) as Map<String, dynamic>;
        _states.clear();
        data.forEach((k, v) {
          _states[k] = v;
          if (k.startsWith('sensor.'))
            _states[k.replaceFirst('sensor.', '')] = v;
        });
        _lastFetchFailed = false;
        _hasFetchedOnce = true;
      } else {
        _lastFetchFailed = true;
      }
    } catch (e) {
      _lastFetchFailed = true;
    } finally {
      _notifier.value++;
    }
  }
}
