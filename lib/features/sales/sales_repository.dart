import 'package:sqflite/sqflite.dart';

import '../../core/database/app_database.dart';
import 'models/cart_item.dart';

class SalesRepository {
  final AppDatabase _appDatabase = AppDatabase.instance;

  Future<List<Map<String, dynamic>>> getProducts({String keyword = ''}) async {
    final db = await _appDatabase.database;
    final search = keyword.trim();

    if (search.isEmpty) {
      return db.query(
        'produks',
        where: 'is_active = ? AND stock > 0',
        whereArgs: [1],
        orderBy: 'nama_produk ASC',
      );
    }

    return db.query(
      'produks',
      where: '''
        is_active = 1
        AND stock > 0
        AND (nama_produk LIKE ? OR barcode LIKE ?)
      ''',
      whereArgs: ['%$search%', '%$search%'],
      orderBy: 'nama_produk ASC',
    );
  }

  Future<List<Map<String, dynamic>>> getCategories() async {
    final db = await _appDatabase.database;
    return db.query('categories', orderBy: 'nama_kategori ASC');
  }

  String _normalizePhone(String phone) {
    return phone.replaceAll(RegExp(r'[^0-9]'), '');
  }

  Future<int?> _resolveCustomer(
    Transaction txn, {
    String? customerName,
    String? phone,
    String? address,
  }) async {
    final name = customerName?.trim() ?? '';
    final phoneValue = phone?.trim() ?? '';
    final addressValue = address?.trim() ?? '';

    if (name.isEmpty && phoneValue.isEmpty) return null;

    if (phoneValue.isNotEmpty) {
      final customers = await txn.query('customers');
      final normalizedPhone = _normalizePhone(phoneValue);

      for (final customer in customers) {
        final savedPhone = (customer['phone'] ?? '').toString();

        if (_normalizePhone(savedPhone) == normalizedPhone) {
          final customerId = customer['id'] as int;

          await txn.update(
            'customers',
            {
              if (name.isNotEmpty) 'nama_customer': name,
              if (addressValue.isNotEmpty) 'address': addressValue,
              'updated_at': DateTime.now().toIso8601String(),
            },
            where: 'id = ?',
            whereArgs: [customerId],
          );

          return customerId;
        }
      }
    }

    final now = DateTime.now().toIso8601String();

    return txn.insert('customers', {
      'nama_customer': name.isEmpty ? 'Pelanggan' : name,
      'phone': phoneValue.isEmpty ? null : phoneValue,
      'address': addressValue.isEmpty ? null : addressValue,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<int> createSale({
    required List<CartItem> items,
    required String jenis,
    String? customerName,
    String? customerPhone,
    String? customerAddress,
    int invoiceDiscount = 0,
    int initialPayment = 0,
    String paymentMethod = 'tunai',
    String? note,
    DateTime? saleDate,
  }) async {
    if (items.isEmpty) {
      throw Exception('Keranjang masih kosong.');
    }

    if (!['regular', 'pre_order'].contains(jenis)) {
      throw Exception('Jenis penjualan tidak valid.');
    }

    if (invoiceDiscount < 0 || initialPayment < 0) {
      throw Exception('Diskon dan pembayaran tidak boleh negatif.');
    }

    if (!['tunai', 'transfer', 'qris', 'lainnya'].contains(paymentMethod)) {
      throw Exception('Metode pembayaran tidak valid.');
    }

    final db = await _appDatabase.database;

    return db.transaction((txn) async {
      int totalPrice = 0;
      int totalHpp = 0;

      // Validasi produk, stok, dan hitung total transaksi.
      for (final item in items) {
        if (item.qty <= 0) {
          throw Exception('Jumlah produk tidak valid.');
        }

        if (item.discount < 0 || item.discount > item.subtotal) {
          throw Exception('Diskon ${item.namaProduk} tidak valid.');
        }

        final products = await txn.query(
          'produks',
          columns: ['id', 'nama_produk', 'stock', 'is_active'],
          where: 'id = ?',
          whereArgs: [item.productId],
          limit: 1,
        );

        if (products.isEmpty) {
          throw Exception('Produk ${item.namaProduk} tidak ditemukan.');
        }

        final product = products.first;

        if (product['is_active'] != 1) {
          throw Exception('Produk ${item.namaProduk} tidak aktif.');
        }

        final stock = (product['stock'] as num).toInt();
        if (stock < item.qty) {
          throw Exception(
            'Stok ${item.namaProduk} tidak mencukupi. '
            'Stok tersedia: $stock pcs.',
          );
        }

        totalPrice += item.total;
        totalHpp += item.totalHpp;
      }

      if (invoiceDiscount > totalPrice) {
        throw Exception('Diskon melebihi total penjualan.');
      }

      final finalPrice = totalPrice - invoiceDiscount;

      // Regular wajib lunas. Pre Order boleh DP atau belum membayar.
      if (jenis == 'regular' && initialPayment != finalPrice) {
        throw Exception(
          'Penjualan Regular wajib dibayar lunas. '
          'Jumlah pembayaran harus $finalPrice.',
        );
      }

      if (initialPayment > finalPrice) {
        throw Exception('Pembayaran melebihi total tagihan.');
      }

      if (initialPayment > 0 && initialPayment < 1000) {
        throw Exception('Minimal pembayaran adalah Rp1.000.');
      }

      final now = DateTime.now();
      final transactionDate = saleDate ?? now;
      final nowIso = now.toIso8601String();

      // Nomor invoice mengikuti urutan ID transaksi: 0001, 0002, dst.
      // Query dilakukan di dalam transaksi agar nomor berikutnya konsisten.
      final sequenceResult = await txn.rawQuery('''
        SELECT seq
        FROM sqlite_sequence
        WHERE name = 'penjualan'
        LIMIT 1
      ''');

      final lastSequence = sequenceResult.isEmpty
          ? 0
          : (sequenceResult.first['seq'] as num).toInt();
      final invoice = (lastSequence + 1).toString().padLeft(4, '0');

      final customerId = await _resolveCustomer(
        txn,
        customerName: customerName,
        phone: customerPhone,
        address: customerAddress,
      );

      final paymentStatus = initialPayment >= finalPrice
          ? 'lunas'
          : initialPayment > 0
          ? 'dp'
          : 'belum_bayar';

      final saleId = await txn.insert('penjualan', {
        'invoice': invoice,
        'customer_id': customerId,
        'jenis': jenis,
        'total_hpp': totalHpp,
        'total_price': totalPrice,
        'discount': invoiceDiscount,
        'final_price': finalPrice,
        'note': note,
        'date': transactionDate.toIso8601String(),
        'payment_status': paymentStatus,
        'created_at': nowIso,
        'updated_at': nowIso,
      });

      for (final item in items) {
        await txn.insert('penjualan_detail', {
          'penjualan_id': saleId,
          'product_id': item.productId,
          'price': item.price,
          'qty': item.qty,
          'discount': item.discount,
          'total': item.total,
          'total_hpp': item.totalHpp,
          'created_at': nowIso,
          'updated_at': nowIso,
        });

        final updated = await txn.rawUpdate(
          '''
          UPDATE produks
          SET stock = stock - ?, updated_at = ?
          WHERE id = ? AND stock >= ? AND is_active = 1
          ''',
          [item.qty, nowIso, item.productId, item.qty],
        );

        if (updated != 1) {
          throw Exception('Gagal mengurangi stok ${item.namaProduk}.');
        }

        await txn.insert('stock_movements', {
          'product_id': item.productId,
          'jenis': 'keluar',
          'qty': item.qty,
          'reference_type': 'penjualan',
          'reference_id': saleId,
          'catatan': jenis == 'pre_order'
              ? 'Reservasi stok Pre Order $invoice'
              : 'Penjualan $invoice',
          'tanggal': transactionDate.toIso8601String(),
          'created_at': nowIso,
        });
      }

      if (initialPayment > 0) {
        await txn.insert('penjualan_pembayaran', {
          'penjualan_id': saleId,
          'jumlah_bayar': initialPayment,
          'metode_bayar': paymentMethod,
          'tanggal_bayar': transactionDate.toIso8601String(),
          'keterangan': jenis == 'regular'
              ? 'Pembayaran lunas'
              : 'Pembayaran awal / DP',
          'created_at': nowIso,
        });
      }

      return saleId;
    });
  }
}
