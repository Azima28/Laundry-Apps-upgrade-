import 'package:flutter_test/flutter_test.dart';
import 'package:laundry_apps/database/models/order_model.dart';
import 'package:laundry_apps/database/models/transaction_model.dart';
import 'package:laundry_apps/services/printer_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'business_name': 'TEST LAUNDRY',
      'business_address': 'Jl. Protokol No. 1',
      'business_phone': '08123456789',
      'printer_receipt_width_mm': 58,
    });
  });

  group('Order & OrderItem Desktop POS Tests', () {
    test('OrderItem correctly handles decimal weights and unit pricing', () {
      final itemKg = OrderItem(
        itemId: 1,
        itemName: 'Cuci Kiloan Reguler',
        quantity: 3,
        quantityDecimal: 3.5,
        weight: 3.5,
        unit: 'kg',
        unitPrice: 8000,
        price: 28000, // 3.5 * 8000
        note: 'Pisah baju putih',
      );

      expect(itemKg.quantityDecimal, 3.5);
      expect(itemKg.unit, 'kg');
      expect(itemKg.unitPrice, 8000);
      expect(itemKg.price, 28000);

      final map = itemKg.toMap();
      expect(map['quantity_decimal'], 3.5);
      expect(map['unit'], 'kg');

      final reconstructed = OrderItem.fromMap(map);
      expect(reconstructed.quantityDecimal, 3.5);
      expect(reconstructed.unit, 'kg');
      expect(reconstructed.price, 28000);
    });

    test('Order handles cash tendered and change amount', () {
      final item = OrderItem(
        itemId: 1,
        itemName: 'Cuci Bedcover',
        quantity: 1,
        quantityDecimal: 1.0,
        unit: 'pcs',
        unitPrice: 25000,
        price: 25000,
      );

      final order = Order(
        id: 101,
        customerName: 'Budi Santoso',
        customerPhone: '+6281234567890',
        orderDate: DateTime(2026, 8, 15, 10, 30),
        totalAmount: 25000,
        items: [item],
        status: 'Pending',
        userId: 1,
        isPaid: true,
        paidAmount: 25000,
        cashTendered: 50000,
        changeAmount: 25000,
        paymentMethod: 'cash',
      );

      expect(order.cashTendered, 50000);
      expect(order.changeAmount, 25000);
      expect(order.isPaid, true);

      final map = order.toMap();
      expect(map['cash_tendered'], 50000);
      expect(map['change_amount'], 25000);

      final reconstructed = Order.fromMap(map, [item]);
      expect(reconstructed.cashTendered, 50000);
      expect(reconstructed.changeAmount, 25000);
    });
  });

  group('TransactionModel Unit & Category Tests', () {
    test('TransactionModel defaults unit based on type', () {
      final ironItem = TransactionModel(
        nama: 'Setrika Reguler',
        harga: 5000,
        type: TransactionType.iron,
        createdAt: DateTime.now(),
      );
      expect(ironItem.unit, 'kg');

      final pcsItem = TransactionModel(
        nama: 'Parfum Laundry Botol',
        harga: 15000,
        type: TransactionType.item,
        createdAt: DateTime.now(),
      );
      expect(pcsItem.unit, 'pcs');
    });
  });

  group('PrinterService ESC/POS Receipt Generator Tests', () {
    test('generateReceiptBytes produces valid ESC/POS byte sequence', () async {
      final item = OrderItem(
        itemId: 1,
        itemName: 'Cuci Kiloan',
        quantity: 2,
        quantityDecimal: 2.5,
        unit: 'kg',
        unitPrice: 8000,
        price: 20000,
      );

      final order = Order(
        id: 999,
        customerName: 'Siti Aminah',
        customerPhone: '+6289999999',
        orderDate: DateTime(2026, 8, 15, 14, 0),
        totalAmount: 20000,
        items: [item],
        status: 'Pending',
        userId: 1,
        isPaid: true,
        paidAmount: 20000,
        cashTendered: 50000,
        changeAmount: 30000,
        paymentMethod: 'cash',
      );

      final bytes58 = await PrinterService.generateReceiptBytes(order, paperWidthMm: 58);
      expect(bytes58.isNotEmpty, true);
      // Check ESC/POS Init header [0x1B, 0x40]
      expect(bytes58[0], 0x1B);
      expect(bytes58[1], 0x40);

      final bytes80 = await PrinterService.generateReceiptBytes(order, paperWidthMm: 80);
      expect(bytes80.isNotEmpty, true);
    });
  });
}
