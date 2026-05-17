import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import '../../database/models/database_helper.dart';
import '../../database/models/machine_model.dart';

class MesinCuciScreen extends StatefulWidget {
  const MesinCuciScreen({Key? key}) : super(key: key);

  @override
  _MesinCuciScreenState createState() => _MesinCuciScreenState();
}

class _MesinCuciScreenState extends State<MesinCuciScreen> {
  final DatabaseHelper _db = DatabaseHelper.instance;
  List<MachineModel> _savedMachines = [];
  List<String> _entities = [];
  List<String> _customOrder = [];
  bool _isLoading = false;
  final TextEditingController _baseUrlCtrl = TextEditingController(text: 'http://azima.local:5001/');
  final Map<String, dynamic> _machineStates = {};

  List<String> get _displayEntities {
    final List<String> names = [];
    // show saved machines first
    for (var m in _savedMachines) {
      if (!names.contains(m.name)) names.add(m.name);
    }
    // then add fetched entities if not already present
    for (var e in _entities) {
      if (!names.contains(e)) names.add(e);
    }
    return names;
  }

  List<String> _orderedEntities() {
    final base = _displayEntities;
    if (_customOrder.isEmpty) return base;
    final List<String> ordered = [];
    for (var name in _customOrder) {
      if (base.contains(name) && !ordered.contains(name)) ordered.add(name);
    }
    for (var name in base) {
      if (!ordered.contains(name)) ordered.add(name);
    }
    return ordered;
  }

  @override
  void initState() {
    super.initState();
    _loadSavedMachines();
    _loadCustomOrder();
    _loadBaseUrl();
  }

  Future<void> _loadBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final url = prefs.getString('machines_base_url_cuci') ?? 'http://azima.local:5001/';
    setState(() => _baseUrlCtrl.text = url);
  }

  Future<void> _saveBaseUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('machines_base_url_cuci', url);
  }

  Future<void> _loadCustomOrder() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList('machines_order_cuci') ?? [];
    setState(() => _customOrder = list);
  }

  Future<void> _saveCustomOrder() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('machines_order_cuci', _customOrder);
  }

  Future<void> _loadSavedMachines() async {
    final items = await _db.getAllMachines(type: 'cuci');
    setState(() {
      _savedMachines = items;
      // ensure saved machines have at least minimal state so they display immediately
      for (var m in items) {
        if (!_machineStates.containsKey(m.name)) {
          _machineStates[m.name] = {
            'state': 'unknown',
            'run_state': '-',
            'remain_time': '-',
            'current_course': '-',
            'url': m.url
          };
        }
      }
    });
  }

  bool _isSaved(String name) {
    return _savedMachines.any((m) => m.name == name);
  }

  Future<void> _saveEntity(String name) async {
    final state = _machineStates[name] as Map<String, dynamic>?;
    final url = state?['url'] ?? '';
    final now = DateTime.now();
    final title = state?['title'] ?? '';
    final m = MachineModel(name: name, url: url, key: title, createdAt: now, machineType: 'cuci');
    await _db.insertMachine(m);
    await _loadSavedMachines();
    // ensure minimal state exists so item shows with info without re-fetch
    if (!_machineStates.containsKey(name)) {
      _machineStates[name] = {'state': 'unknown', 'run_state': '-', 'remain_time': '-', 'current_course': '-', 'url': url};
    }
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Mesin disimpan')));
  }

  Future<void> _removeSavedEntity(String name) async {
    try {
      final m = _savedMachines.firstWhere((m) => m.name == name);
      if (m.id != null) {
        await _db.deleteMachine(m.id!);
        await _loadSavedMachines();
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Mesin dihapus dari database')));
      }
    } catch (_) {}
  }

  Future<void> _testUrl(String name) async {
    final state = _machineStates[name] as Map<String, dynamic>?;
    String? url = state?['url'] as String?;
    if ((url == null || url.isEmpty)) {
      // try saved machine
      for (var m in _savedMachines) {
        if (m.name == name) {
          url = m.url;
          break;
        }
      }
    }

    if (url == null || url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('URL tidak tersedia untuk mesin ini')));
      return;
    }

    // Show loading dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const AlertDialog(content: SizedBox(height: 80, child: Center(child: CircularProgressIndicator()))),
    );

    try {
      final res = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 10));
      Navigator.pop(context); // close loading
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Hasil Test URL'),
          content: SingleChildScrollView(child: Text('Request: $url\n\nStatus: ${res.statusCode}\n\nBody:\n${res.body}')),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tutup'))],
        ),
      );
    } catch (e) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error saat request: $e')));
    }
  }

  Future<void> _showEditDialog(String name, String displayTitle) async {
    final state = _machineStates[name] as Map<String, dynamic>? ?? {};
    MachineModel? savedModel;
    for (var m in _savedMachines) {
      if (m.name == name) {
        savedModel = m;
        break;
      }
    }

    final titleCtrl = TextEditingController(text: (savedModel?.key.isNotEmpty == true) ? savedModel!.key : (state['title'] ?? ''));
    final urlCtrl = TextEditingController(text: (savedModel != null && savedModel.url.isNotEmpty) ? savedModel.url : (state['url'] ?? ''));
    final runCtrl = TextEditingController(text: state['state'] ?? '');
    final remainCtrl = TextEditingController(text: state['remain_time'] ?? '');
    final courseCtrl = TextEditingController(text: state['current_course'] ?? '');

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Edit $displayTitle'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title (label)')),
              const SizedBox(height: 8),
              TextField(controller: urlCtrl, decoration: const InputDecoration(labelText: 'URL')),
              const SizedBox(height: 8),
              TextField(controller: runCtrl, decoration: const InputDecoration(labelText: 'State (on/off)')),
              const SizedBox(height: 8),
              TextField(controller: remainCtrl, decoration: const InputDecoration(labelText: 'Remain Time')),
              const SizedBox(height: 8),
              TextField(controller: courseCtrl, decoration: const InputDecoration(labelText: 'Current Course')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF3F51B5)),
            onPressed: () async {
              // update in-memory state
              _machineStates[name] = {
                'state': runCtrl.text.trim(),
                'run_state': state['run_state'] ?? '-',
                'remain_time': remainCtrl.text.trim(),
                'current_course': courseCtrl.text.trim(),
                'url': urlCtrl.text.trim(),
                'title': titleCtrl.text.trim(),
              };

              // if saved, update DB record
              final isSaved = _isSaved(name);
              if (isSaved && savedModel != null) {
                try {
                  final updated = MachineModel(
                    id: savedModel.id,
                    name: savedModel.name,
                    url: urlCtrl.text.trim(),
                    key: titleCtrl.text.trim(),
                    createdAt: savedModel.createdAt,
                    machineType: savedModel.machineType,
                  );
                  await _db.updateMachine(updated);
                  await _loadSavedMachines();
                } catch (e) {
                  // ignore
                }
              }

              setState(() {});
              Navigator.pop(context);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddMachineDialog() async {
    final nameCtrl = TextEditingController();
    final labelCtrl = TextEditingController();
    final urlCtrl = TextEditingController(text: _baseUrlCtrl.text);

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tambah Mesin Manual'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'ID Mesin (Unik)',
                  hintText: 'misal: cuci_01',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(
                  labelText: 'Label Mesin',
                  hintText: 'misal: Mesin 1',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: urlCtrl,
                decoration: const InputDecoration(
                  labelText: 'URL Mesin',
                  hintText: 'http://ip_mesin:5001/',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF3F51B5)),
            onPressed: () async {
              final name = nameCtrl.text.trim();
              final label = labelCtrl.text.trim();
              final url = urlCtrl.text.trim();

              if (name.isEmpty || url.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ID dan URL wajib diisi')));
                return;
              }

              final now = DateTime.now();
              final m = MachineModel(
                name: name,
                url: url,
                key: label.isNotEmpty ? label : name,
                createdAt: now,
                machineType: 'cuci',
              );

              await _db.insertMachine(m);
              await _loadSavedMachines();
              
              // Ensure we have a state entry for it
              if (!_machineStates.containsKey(name)) {
                _machineStates[name] = {
                  'state': 'unknown',
                  'run_state': '-',
                  'remain_time': '-',
                  'current_course': '-',
                  'url': url,
                  'title': label
                };
              }

              setState(() {});
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Mesin manual berhasil ditambahkan')));
            },
            child: const Text('Tambah', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _fetchFromUrl() async {
    final url = _baseUrlCtrl.text.trim();
    if (url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Masukkan URL')));
      return;
    }
    await _saveBaseUrl(url);

    setState(() => _isLoading = true);
    try {
      final res = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final Map<String, dynamic> data = json.decode(res.body) as Map<String, dynamic>;
        _machineStates.clear();
        _entities = [];
        data.forEach((key, value) {
          if (value is Map<String, dynamic>) {
            _machineStates[key] = value;
            _entities.add(key);
          }
        });
        setState(() {});
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Request failed: ${res.statusCode}')));
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mesin Cuci'),
        backgroundColor: const Color(0xFF3F51B5),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle_outline),
            tooltip: 'Tambah Manual',
            onPressed: () => _showAddMachineDialog(),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Card(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _baseUrlCtrl,
                        decoration: InputDecoration(labelText: 'Base URL', hintText: 'http://azima.local:5001/', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8))),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF3F51B5)),
                      onPressed: _fetchFromUrl,
                      child: const Text('Fetch', style: TextStyle(color: Colors.white)),
                    )
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _orderedEntities().isEmpty
                      ? const Center(child: Text('Belum ada mesin. Tekan Fetch untuk memuat.'))
                      : ReorderableListView(
                          padding: const EdgeInsets.all(0),
                          onReorder: (oldIndex, newIndex) async {
                            final list = List<String>.from(_orderedEntities());
                            if (newIndex > oldIndex) newIndex -= 1;
                            final item = list.removeAt(oldIndex);
                            list.insert(newIndex, item);
                            setState(() => _customOrder = list);
                            await _saveCustomOrder();
                          },
                          children: List.generate(_orderedEntities().length, (idx) {
                            final key = _orderedEntities()[idx];
                            final state = _machineStates[key] as Map<String, dynamic>?;
                            final machineState = state?['state'] ?? '-';
                            final remain = state?['remain_time'] ?? '-';
                            final course = state?['current_course'] ?? '-';
                            final saved = _isSaved(key);
                            MachineModel? savedModel;
                            for (var m in _savedMachines) {
                              if (m.name == key) {
                                savedModel = m;
                                break;
                              }
                            }
                            final title = (state?['title'] as String?) ?? (savedModel?.key ?? '');
                            final displayTitle = title.isNotEmpty ? title : key;
                            return Padding(
                              key: ValueKey(key),
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Card(
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                child: ListTile(
                                  title: Text(displayTitle, style: const TextStyle(fontWeight: FontWeight.bold)),
                                  subtitle: Text('$key\nStatus: $machineState · Sisa: $remain · Course: $course'),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.edit, color: Colors.indigo),
                                        tooltip: 'Edit',
                                        onPressed: () => _showEditDialog(key, displayTitle),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.link, color: Colors.blueAccent),
                                        tooltip: 'Test URL',
                                        onPressed: () => _testUrl(key),
                                      ),
                                      if (!saved) ...[
                                        IconButton(
                                          icon: const Icon(Icons.save, color: Colors.green),
                                          tooltip: 'Simpan mesin',
                                          onPressed: () => _saveEntity(key),
                                        ),
                                      ] else ...[
                                        IconButton(
                                          icon: const Icon(Icons.delete, color: Colors.redAccent),
                                          tooltip: 'Hapus dari DB',
                                          onPressed: () => _removeSavedEntity(key),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
