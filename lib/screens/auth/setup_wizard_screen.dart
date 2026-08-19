import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../database/models/database_helper.dart';
import '../../database/models/transaction_model.dart';
import '../../database/models/user_model.dart';
import '../../utils/app_colors.dart';

class ServiceDraft {
  String name;
  int price;
  String unit;
  String category;
  TransactionType type;
  String? machineType;
  int durationDays;
  bool isEnabled;

  ServiceDraft({
    required this.name,
    required this.price,
    required this.unit,
    required this.category,
    required this.type,
    this.machineType,
    required this.durationDays,
    this.isEnabled = true,
  });
}

class SetupWizardScreen extends StatefulWidget {
  const SetupWizardScreen({super.key});

  @override
  State<SetupWizardScreen> createState() => _SetupWizardScreenState();
}

class _SetupWizardScreenState extends State<SetupWizardScreen> {
  int _currentStep = 0;
  bool _isSubmitting = false;

  // Step 1: Store & Identity
  final _storeNameCtrl = TextEditingController(text: 'Laundry Pro Express');
  final _storeSloganCtrl = TextEditingController(text: 'Bersih, Rapi, Wangi & Tepat Waktu');
  final _storeAddressCtrl = TextEditingController();
  final _storePhoneCtrl = TextEditingController();

  // Step 2: Admin Account & Security PIN
  final _adminUsernameCtrl = TextEditingController(text: 'admin');
  final _adminPasswordCtrl = TextEditingController();
  final _adminConfirmPassCtrl = TextEditingController();
  final _supervisorPinCtrl = TextEditingController(text: '123456');
  bool _obscurePass = true;

  // Step 3: Physical Machines
  int _washerCount = 4;
  String _washerBrand = 'LG 10Kg';
  int _dryerCount = 3;
  String _dryerBrand = 'Maytag';
  final _iotBaseUrlCtrl = TextEditingController(text: 'http://azima.local:5001/');

  // Step 4: Starter Services
  final List<ServiceDraft> _services = [
    ServiceDraft(
      name: 'Cuci Kiloan Reguler',
      price: 7000,
      unit: 'kg',
      category: 'Kiloan',
      type: TransactionType.item,
      machineType: 'cuci',
      durationDays: 2,
    ),
    ServiceDraft(
      name: 'Cuci Kilat Express',
      price: 10000,
      unit: 'kg',
      category: 'Express',
      type: TransactionType.item,
      machineType: 'cuci',
      durationDays: 1,
    ),
    ServiceDraft(
      name: 'Setrika / Gosok Saja',
      price: 4000,
      unit: 'kg',
      category: 'Setrika',
      type: TransactionType.iron,
      machineType: null,
      durationDays: 1,
    ),
    ServiceDraft(
      name: 'Cuci Bed Cover Satuan',
      price: 25000,
      unit: 'pcs',
      category: 'Satuan',
      type: TransactionType.item,
      machineType: 'cuci',
      durationDays: 3,
    ),
  ];

  @override
  void dispose() {
    _storeNameCtrl.dispose();
    _storeSloganCtrl.dispose();
    _storeAddressCtrl.dispose();
    _storePhoneCtrl.dispose();
    _adminUsernameCtrl.dispose();
    _adminPasswordCtrl.dispose();
    _adminConfirmPassCtrl.dispose();
    _supervisorPinCtrl.dispose();
    _iotBaseUrlCtrl.dispose();
    super.dispose();
  }

  void _nextStep() {
    if (_currentStep == 0) {
      if (_storeNameCtrl.text.trim().isEmpty) {
        _showError('Nama Toko wajib diisi');
        return;
      }
    } else if (_currentStep == 1) {
      if (_adminUsernameCtrl.text.trim().isEmpty) {
        _showError('Username Admin wajib diisi');
        return;
      }
      if (_adminPasswordCtrl.text.isEmpty || _adminPasswordCtrl.text.length < 4) {
        _showError('Password Admin minimal 4 karakter');
        return;
      }
      if (_adminPasswordCtrl.text != _adminConfirmPassCtrl.text) {
        _showError('Konfirmasi password tidak cocok');
        return;
      }
      if (_supervisorPinCtrl.text.length != 6) {
        _showError('Master PIN Supervisor harus 6 digit angka');
        return;
      }
    } else if (_currentStep == 2) {
      if (_washerCount <= 0 && _dryerCount <= 0) {
        _showError('Minimal harus ada 1 mesin cuci atau pengering');
        return;
      }
    }

    if (_currentStep < 3) {
      setState(() => _currentStep++);
    } else {
      _finishSetup();
    }
  }

  void _prevStep() {
    if (_currentStep > 0) {
      setState(() => _currentStep--);
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: AppColors.danger),
    );
  }

  Future<void> _finishSetup() async {
    setState(() => _isSubmitting = true);
    final db = await DatabaseHelper.instance.database;

    try {
      int adminId = 0;

      // 1. ATOMIC SQLITE COMMIT
      await db.transaction((txn) async {
        // A. Insert Admin User
        adminId = await txn.insert('users', {
          'username': _adminUsernameCtrl.text.trim(),
          'password': _adminPasswordCtrl.text,
          'role': 'admin',
          'is_active': 1,
          'created_at': DateTime.now().toIso8601String(),
        });

        // B. Insert Washers
        for (int i = 1; i <= _washerCount; i++) {
          final padNum = i.toString().padLeft(2, '0');
          final washerName = 'Washer $padNum ($_washerBrand)';
          await txn.insert('machines', {
            'machine_type': 'cuci',
            'name': washerName,
            'url': _iotBaseUrlCtrl.text.trim(),
            'key': 'switch.washer_$i',
            'created_at': DateTime.now().toIso8601String(),
          });
        }

        // C. Insert Dryers
        for (int i = 1; i <= _dryerCount; i++) {
          final padNum = i.toString().padLeft(2, '0');
          final dryerName = 'Dryer $padNum ($_dryerBrand)';
          await txn.insert('machines', {
            'machine_type': 'pengering',
            'name': dryerName,
            'url': _iotBaseUrlCtrl.text.trim(),
            'key': 'switch.dryer_$i',
            'created_at': DateTime.now().toIso8601String(),
          });
        }

        // D. Insert Starter Packages
        for (final s in _services.where((s) => s.isEnabled)) {
          await txn.insert('transactions', {
            'nama': s.name,
            'harga': s.price,
            'stock': 0,
            'is_unlimited_stock': 1,
            'is_staff_restockable': 0,
            'unit': s.unit,
            'category': s.category,
            'type': s.type.index,
            'machine_type': s.machineType,
            'machine_id': s.machineType != null ? 1 : null,
            'parent_id': null,
            'is_used': 0,
            'duration_days': s.durationDays,
            'created_at': DateTime.now().toIso8601String(),
          });
        }
      });

      // 2. SAVE PREFERENCES
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('is_setup_completed', true);
      await prefs.setString('business_name', _storeNameCtrl.text.trim());
      await prefs.setString('business_slogan', _storeSloganCtrl.text.trim());
      await prefs.setString('business_address', _storeAddressCtrl.text.trim());
      await prefs.setString('business_phone', _storePhoneCtrl.text.trim());
      await prefs.setString('admin_pin', _supervisorPinCtrl.text.trim());
      await prefs.setString('machines_base_url_cuci', _iotBaseUrlCtrl.text.trim());
      await prefs.setString('machines_base_url_pengering', _iotBaseUrlCtrl.text.trim());
      await prefs.setInt('user_id', adminId);

      final adminUser = UserModel(
        id: adminId,
        username: _adminUsernameCtrl.text.trim(),
        password: _adminPasswordCtrl.text,
        role: 'admin',
      );

      if (!mounted) return;

      // 3. SUCCESS HANDOFF DIALOG
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.check_circle_rounded, color: AppColors.success, size: 28),
              SizedBox(width: 10),
              Text('Setup Berhasil Selesai!', style: TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Selamat! Toko "${_storeNameCtrl.text}" telah berhasil dikonfigurasi dengan:',
                style: const TextStyle(color: AppColors.textPrimary, height: 1.4),
              ),
              const SizedBox(height: 12),
              Text('• $_washerCount Unit Mesin Cuci ($_washerBrand)', style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('• $_dryerCount Unit Mesin Pengering ($_dryerBrand)', style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('• ${_services.where((s) => s.isEnabled).length} Paket Layanan Dasar Siap Pakai', style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('• Akun Admin: ${_adminUsernameCtrl.text.trim()}', style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.primary)),
              const SizedBox(height: 16),
              const Text('Silakan pilih menu tujuan untuk memulai operasional:'),
            ],
          ),
          actions: [
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).pushNamedAndRemoveUntil('/admin_dashboard', (r) => false, arguments: adminUser);
              },
              icon: const Icon(Icons.admin_panel_settings_rounded),
              label: const Text('Buka Portal Admin'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
              onPressed: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).pushNamedAndRemoveUntil('/dashboard', (r) => false, arguments: adminUser);
              },
              icon: const Icon(Icons.point_of_sale_rounded),
              label: const Text('Buka Kasir POS (F1)'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        _showError('Gagal menyelesaikan wizard: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: Container(
          width: 960,
          height: 640,
          margin: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
            boxShadow: AppGeometry.elevationMedium,
          ),
          child: Row(
            children: [
              // Left Stepper Sidebar
              Container(
                width: 280,
                padding: const EdgeInsets.all(24),
                decoration: const BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(20),
                    bottomLeft: Radius.circular(20),
                  ),
                  border: Border(right: BorderSide(color: AppColors.border)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.local_laundry_service_rounded, color: AppColors.primary, size: 24),
                        ),
                        const SizedBox(width: 10),
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('LAUNDRY PRO', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: AppColors.textPrimary)),
                            Text('First-Time Setup Wizard', style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 32),
                    _buildStepIndicator(0, Icons.storefront_rounded, 'Profil & Identitas Toko', 'Nama, Alamat, WhatsApp'),
                    const SizedBox(height: 20),
                    _buildStepIndicator(1, Icons.security_rounded, 'Akun Admin & Master PIN', 'Akses Supervisor & Void'),
                    const SizedBox(height: 20),
                    _buildStepIndicator(2, Icons.local_laundry_service_rounded, 'Unit Mesin Cuci & Kering', 'Kapasitas & Jumlah Mesin'),
                    const SizedBox(height: 20),
                    _buildStepIndicator(3, Icons.inventory_2_rounded, 'Paket Layanan Dasar', 'Tarif Kiloan & Satuan'),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primaryBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.info_outline_rounded, size: 16, color: AppColors.primary),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Konfigurasi ini dapat Anda ubah kapan saja di menu Pengaturan Admin.',
                              style: TextStyle(fontSize: 11, color: AppColors.primaryDark),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Right Form Container
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          child: _buildStepContent(),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Divider(color: AppColors.border),
                      const SizedBox(height: 12),

                      // Navigation Actions
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          if (_currentStep > 0)
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              onPressed: _isSubmitting ? null : _prevStep,
                              child: const Text('Sebelumnya'),
                            )
                          else
                            const SizedBox.shrink(),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: _isSubmitting ? null : _nextStep,
                            icon: _isSubmitting
                                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : Icon(_currentStep == 3 ? Icons.check_circle_rounded : Icons.arrow_forward_rounded, size: 18),
                            label: Text(
                              _currentStep == 3 ? 'Selesai & Mulai Operasional' : 'Lanjutkan Langkah ${_currentStep + 2}',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStepIndicator(int stepIndex, IconData icon, String title, String subtitle) {
    final isDone = _currentStep > stepIndex;
    final isCurrent = _currentStep == stepIndex;

    Color color;
    if (isDone) {
      color = AppColors.success;
    } else if (isCurrent) {
      color = AppColors.primary;
    } else {
      color = AppColors.textMuted;
    }

    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: isCurrent
                ? AppColors.primary
                : (isDone ? AppColors.successBg : AppColors.surface),
            shape: BoxShape.circle,
            border: Border.all(
              color: isCurrent ? AppColors.primary : (isDone ? AppColors.success : AppColors.border),
              width: 2,
            ),
          ),
          child: Icon(
            isDone ? Icons.check : icon,
            size: 18,
            color: isCurrent ? Colors.white : color,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontWeight: isCurrent ? FontWeight.bold : FontWeight.w600,
                  fontSize: 13,
                  color: isCurrent ? AppColors.textPrimary : AppColors.textSecondary,
                ),
              ),
              Text(subtitle, style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStepContent() {
    switch (_currentStep) {
      case 0:
        return _buildStep1Identity();
      case 1:
        return _buildStep2Security();
      case 2:
        return _buildStep3Machines();
      case 3:
        return _buildStep4Services();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildStep1Identity() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Langkah 1: Identitas & Profil Toko', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
        const SizedBox(height: 4),
        const Text('Informasi ini akan otomatis tercetak di header struk nota kasir dan pesan WhatsApp pelanggan.', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
        const SizedBox(height: 24),
        TextField(
          controller: _storeNameCtrl,
          decoration: InputDecoration(
            labelText: 'Nama Usaha / Outlet Laundry *',
            prefixIcon: const Icon(Icons.store_rounded, color: AppColors.primary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _storeSloganCtrl,
          decoration: InputDecoration(
            labelText: 'Slogan / Tagline Usaha',
            prefixIcon: const Icon(Icons.star_outline_rounded, color: AppColors.primary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _storePhoneCtrl,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(
            labelText: 'Nomor WhatsApp Toko (Untuk Kirim Resi) *',
            prefixText: '+62 ',
            hintText: '8123456789',
            prefixIcon: const Icon(Icons.phone_rounded, color: AppColors.primary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _storeAddressCtrl,
          maxLines: 2,
          decoration: InputDecoration(
            labelText: 'Alamat Lengkap Outlet *',
            hintText: 'Jl. Ahmad Yani No. 123, Bandung',
            prefixIcon: const Icon(Icons.location_on_outlined, color: AppColors.primary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ],
    );
  }

  Widget _buildStep2Security() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Langkah 2: Akun Administrator & Master PIN', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
        const SizedBox(height: 4),
        const Text('Buat akun administrator utama untuk mengelola seluruh data, laporan keuangan, dan otorisasi kasir.', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
        const SizedBox(height: 24),
        TextField(
          controller: _adminUsernameCtrl,
          decoration: InputDecoration(
            labelText: 'Username Admin *',
            prefixIcon: const Icon(Icons.person_rounded, color: AppColors.primary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _adminPasswordCtrl,
          obscureText: _obscurePass,
          decoration: InputDecoration(
            labelText: 'Password Admin *',
            prefixIcon: const Icon(Icons.lock_outline_rounded, color: AppColors.primary),
            suffixIcon: IconButton(
              icon: Icon(_obscurePass ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _obscurePass = !_obscurePass),
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _adminConfirmPassCtrl,
          obscureText: _obscurePass,
          decoration: InputDecoration(
            labelText: 'Konfirmasi Password Admin *',
            prefixIcon: const Icon(Icons.lock_reset_rounded, color: AppColors.primary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _supervisorPinCtrl,
          keyboardType: TextInputType.number,
          maxLength: 6,
          decoration: InputDecoration(
            labelText: 'Master PIN Supervisor (6 Digit) *',
            helperText: 'Digunakan kasir untuk meminta otorisasi diskon khusus, buka laci kas, atau void order.',
            prefixIcon: const Icon(Icons.pin_rounded, color: AppColors.primary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ],
    );
  }

  Widget _buildStep3Machines() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Langkah 3: Konfigurasi Mesin Fisik Toko', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
        const SizedBox(height: 4),
        const Text('Tentukan jumlah mesin cuci dan pengering yang Anda miliki di toko.', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
        const SizedBox(height: 24),

        // Washer Stepper
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: AppColors.infoBg, borderRadius: BorderRadius.circular(10)),
                child: const Icon(Icons.local_laundry_service_rounded, color: AppColors.info, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Unit Mesin Cuci (Washers)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    Text('Model: $_washerBrand', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.remove_circle_outline, color: AppColors.textSecondary),
                onPressed: () {
                  if (_washerCount > 1) setState(() => _washerCount--);
                },
              ),
              Text('$_washerCount Unit', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: AppColors.primary)),
              IconButton(
                icon: const Icon(Icons.add_circle_outline, color: AppColors.primary),
                onPressed: () => setState(() => _washerCount++),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Dryer Stepper
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: AppColors.warningBg, borderRadius: BorderRadius.circular(10)),
                child: const Icon(Icons.wb_sunny_rounded, color: AppColors.warningDark, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Unit Mesin Pengering (Dryers)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    Text('Model: $_dryerBrand', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.remove_circle_outline, color: AppColors.textSecondary),
                onPressed: () {
                  if (_dryerCount > 0) setState(() => _dryerCount--);
                },
              ),
              Text('$_dryerCount Unit', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: AppColors.warningDark)),
              IconButton(
                icon: const Icon(Icons.add_circle_outline, color: AppColors.warningDark),
                onPressed: () => setState(() => _dryerCount++),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        TextField(
          controller: _iotBaseUrlCtrl,
          decoration: InputDecoration(
            labelText: 'IoT Relay Server URL (Opsional)',
            helperText: 'Default: http://azima.local:5001/ (Bisa dikosongkan jika sistem standalone)',
            prefixIcon: const Icon(Icons.router_rounded, color: AppColors.primary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ],
    );
  }

  Widget _buildStep4Services() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Langkah 4: Paket Layanan Dasar Laundry', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
        const SizedBox(height: 4),
        const Text('Kami menyiapkan daftar layanan standar untuk langsung Anda gunakan di kasir POS. Anda dapat menyesuaikan tarifnya sekarang:', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
        const SizedBox(height: 20),

        ...List.generate(_services.length, (idx) {
          final s = _services[idx];
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: AppColors.border)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  Checkbox(
                    value: s.isEnabled,
                    onChanged: (val) => setState(() => s.isEnabled = val ?? true),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        Text('${s.category} • Durasi: ${s.durationDays} Hari', style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 140,
                    child: TextFormField(
                      initialValue: s.price.toString(),
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        isDense: true,
                        prefixText: 'Rp ',
                        suffixText: '/ ${s.unit}',
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onChanged: (val) {
                        s.price = int.tryParse(val.replaceAll(RegExp(r'[^0-9]'), '')) ?? s.price;
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}
