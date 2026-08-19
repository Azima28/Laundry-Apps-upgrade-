import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import '../database/models/order_model.dart';
import '../database/models/database_helper.dart';
import '../utils/currency_format.dart';
import 'package:permission_handler/permission_handler.dart';

class PrinterService {
  /// Request necessary permissions for Bluetooth printing on mobile.
  static Future<bool> requestPermissions() async {
    if (Platform.isAndroid) {
      try {
        Map<Permission, PermissionStatus> modernStatuses = await [
          Permission.bluetoothScan,
          Permission.bluetoothConnect,
          Permission.bluetoothAdvertise,
        ].request();

        PermissionStatus locationStatus = await Permission.location.request();
        PermissionStatus legacyBtStatus = await Permission.bluetooth.request();

        bool modernGranted = modernStatuses[Permission.bluetoothScan]?.isGranted == true &&
            modernStatuses[Permission.bluetoothConnect]?.isGranted == true;
        bool legacyGranted = locationStatus.isGranted && legacyBtStatus.isGranted;

        return modernGranted || legacyGranted;
      } catch (_) {
        return false;
      }
    }
    return true; // Desktop platforms
  }

  /// Builds ESC/POS thermal receipt bytes dynamically for 58mm or 80mm paper width.
  static Future<List<int>> generateReceiptBytes(Order order, {int paperWidthMm = 58}) async {
    final prefs = await SharedPreferences.getInstance();
    final businessName = prefs.getString('business_name') ?? 'LAUNDRY POS PRO';
    final businessAddress = prefs.getString('business_address') ?? 'Outlet Utama';
    final businessPhone = prefs.getString('business_phone') ?? '';

    final int cols = paperWidthMm >= 80 ? 48 : 32;
    final divider = '-' * cols;

    List<int> bytes = [];

    // 1. Reset / Initialize printer
    bytes += [0x1B, 0x40];

    // 2. Header (Center)
    bytes += [0x1B, 0x61, 0x01]; // Center align
    bytes += [0x1B, 0x45, 0x01]; // Bold on
    bytes += [0x1D, 0x21, 0x11]; // Double width & height
    bytes += '$businessName\n'.codeUnits;
    bytes += [0x1D, 0x21, 0x00]; // Normal font
    bytes += [0x1B, 0x45, 0x00]; // Bold off

    if (businessAddress.isNotEmpty) bytes += '$businessAddress\n'.codeUnits;
    if (businessPhone.isNotEmpty) bytes += 'Telp: $businessPhone\n'.codeUnits;

    // 3. Order Information
    bytes += [0x1B, 0x61, 0x00]; // Left align
    bytes += '$divider\n'.codeUnits;
    bytes += 'Nota: #${order.id}\n'.codeUnits;
    bytes += 'Pelanggan: ${order.customerName}\n'.codeUnits;
    if (order.customerPhone != null && order.customerPhone!.isNotEmpty) {
      bytes += 'No. HP: ${order.customerPhone}\n'.codeUnits;
    }

    final d = order.orderDate;
    final dateStr = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    bytes += 'Tgl Pesan: $dateStr\n'.codeUnits;

    // Estimate pickup date
    int maxDays = 0;
    try {
      final db = DatabaseHelper.instance;
      for (var item in order.items) {
        final trans = await db.getTransaction(item.itemId);
        if (trans != null && trans.durationDays != null && trans.durationDays! > maxDays) {
          maxDays = trans.durationDays!;
        }
      }
    } catch (_) {
      // Fallback gracefully if database is not accessible
    }

    if (maxDays > 0) {
      final pickup = d.add(Duration(days: maxDays));
      final pDateStr = '${pickup.year}-${pickup.month.toString().padLeft(2, '0')}-${pickup.day.toString().padLeft(2, '0')}';
      bytes += [0x1B, 0x45, 0x01]; // Bold on
      bytes += 'Estimasi Selesai: $pDateStr\n'.codeUnits;
      bytes += [0x1B, 0x45, 0x00]; // Bold off
    }

    bytes += '$divider\n'.codeUnits;

    // 4. Itemized Table
    for (var item in order.items) {
      final isKg = item.unit == 'kg' || item.weight > 0;
      final qtyStr = isKg ? '${item.quantityDecimal.toStringAsFixed(2)} kg' : '${item.quantity} ${item.unit}';
      final priceStr = formatNumber(item.price);

      // Line 1: Item Name
      bytes += '${item.itemName}\n'.codeUnits;

      // Line 2: Qty x UnitPrice -> Subtotal (Right aligned)
      final calcStr = '  $qtyStr x ${formatNumber(item.unitPrice)}';
      final spaceCount = (cols - calcStr.length - priceStr.length).clamp(1, cols);
      final line2 = '$calcStr${' ' * spaceCount}$priceStr\n';
      bytes += line2.codeUnits;

      if (item.note != null && item.note!.isNotEmpty) {
        bytes += '  * ${item.note}\n'.codeUnits;
      }
    }

    bytes += '$divider\n'.codeUnits;

    // 5. Payment Summary
    final totalStr = formatRp(order.totalAmount);
    final totalLabel = 'TOTAL:';
    final totalSpaces = (cols - totalLabel.length - totalStr.length).clamp(1, cols);
    bytes += [0x1B, 0x45, 0x01]; // Bold on
    bytes += '$totalLabel${' ' * totalSpaces}$totalStr\n'.codeUnits;
    bytes += [0x1B, 0x45, 0x00]; // Bold off

    final bool isLunas = order.isPaid || order.paidAmount >= order.totalAmount;
    final int sisaTagihan = order.totalAmount - order.paidAmount;

    if (isLunas) {
      bytes += 'Metode: ${order.paymentMethod.toUpperCase()}\n'.codeUnits;
      if (order.cashTendered > 0) {
        final cashStr = formatRp(order.cashTendered);
        final changeStr = formatRp(order.changeAmount);
        bytes += 'Tunai: $cashStr\n'.codeUnits;
        bytes += 'Kembalian: $changeStr\n'.codeUnits;
      }
      bytes += [0x1B, 0x45, 0x01];
      bytes += 'STATUS: LUNAS\n'.codeUnits;
      bytes += [0x1B, 0x45, 0x00];
    } else if (order.paidAmount > 0) {
      bytes += 'Telah Dibayar (DP): ${formatRp(order.paidAmount)}\n'.codeUnits;
      bytes += [0x1B, 0x45, 0x01];
      bytes += 'SISA TAGIHAN: ${formatRp(sisaTagihan)}\n'.codeUnits;
      bytes += 'STATUS: BELUM LUNAS\n'.codeUnits;
      bytes += [0x1B, 0x45, 0x00];
    } else {
      bytes += [0x1B, 0x45, 0x01];
      bytes += 'SISA TAGIHAN: ${formatRp(sisaTagihan)}\n'.codeUnits;
      bytes += 'STATUS: BELUM BAYAR\n'.codeUnits;
      bytes += [0x1B, 0x45, 0x00];
    }

    bytes += '$divider\n'.codeUnits;

    // 6. Footer (Centered)
    bytes += [0x1B, 0x61, 0x01]; // Center align
    bytes += 'Simpan struk ini sebagai bukti\npengambilan pakaian.\n'.codeUnits;
    bytes += 'Terima kasih atas kunjungan Anda!\n'.codeUnits;

    // Open Cash Drawer on cash payment
    if (order.paymentMethod.toLowerCase() == 'cash') {
      bytes += [0x1B, 0x70, 0x00, 0x19, 0xFA]; // ESC p 0 25 250
    }

    // Feed lines & Paper Cut
    bytes += '\n\n\n'.codeUnits;
    bytes += [0x1D, 0x56, 0x00]; // GS V 0 (Full Cut)

    return bytes;
  }

  /// Prints an order receipt via Bluetooth (mobile) or Network Socket / Spooler (desktop).
  static Future<bool> printOrder(Order order) async {
    final prefs = await SharedPreferences.getInstance();
    final width = prefs.getInt('printer_receipt_width_mm') ?? 58;
    final bytes = await generateReceiptBytes(order, paperWidthMm: width);

    // 1. Mobile Android Bluetooth Pipeline
    if (Platform.isAndroid) {
      final address = prefs.getString('printer_bt_address') ?? '';
      if (address.isEmpty) return false;

      bool connected = await PrintBluetoothThermal.connectionStatus;
      if (!connected) {
        connected = await PrintBluetoothThermal.connect(macPrinterAddress: address);
        if (!connected) return false;
      }
      return await PrintBluetoothThermal.writeBytes(bytes);
    }

    // 2. Desktop Windows / Linux / macOS Network Socket Pipeline
    final printerIp = prefs.getString('printer_ip') ?? '';
    final printerPort = prefs.getInt('printer_port') ?? 9100;

    if (printerIp.isNotEmpty) {
      try {
        final socket = await Socket.connect(printerIp, printerPort, timeout: const Duration(seconds: 4));
        socket.add(bytes);
        await socket.flush();
        await socket.close();
        return true;
      } catch (e) {
        print('PrinterService Desktop Network Error: $e');
        return false;
      }
    }

    return true;
  }
}
