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
    // Sisakan angka saja.
    var normalized = phone.replaceAll(RegExp(r'[^0-9]'), '');

    // Samakan format nomor Indonesia:
    // +62812xxxx -> 0812xxxx
    // 62812xxxx  -> 0812xxxx
    if (normalized.startsWith('62')) {
      normalized = '0${normalized.substring(2)}';
    }

    return normalized;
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

    if (name.isEmpty && phoneValue.isEmpty) {
      return null;
    }

    final normalizedPhone = phoneValue.isEmpty
        ? ''
        : _normalizePhone(phoneValue);

    // Cari pelanggan berdasarkan nomor telepon yang sudah dinormalisasi.
    if (normalizedPhone.isNotEmpty) {
      final customers = await txn.query('customers');

      for (final customer in customers) {
        final savedPhone = (customer['phone'] ?? '').toString().trim();

        if (savedPhone.isEmpty) continue;

        final normalizedSavedPhone = _normalizePhone(savedPhone);

        if (normalizedSavedPhone == normalizedPhone) {
          final customerId = (customer['id'] as num).toInt();

          // Perbarui informasi pelanggan yang cocok.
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

    // Jika pelanggan belum ditemukan, buat pelanggan baru.
    final now = DateTime.now().toIso8601String();

    return txn.insert('customers', {
      'nama_customer': name.isEmpty ? 'Pelanggan' : name,
      'phone': phoneValue.isEmpty ? null : phoneValue,
      'address': addressValue.isEmpty ? null : addressValue,
      'created_at': now,
      'updated_at': now,
    });
  }



  Future<void> updatePreOrder({
    required int saleId,
    required List<CartItem> items,
  }) async {
    if (items.isEmpty) {
      throw Exception('Pesanan tidak boleh kosong.');
    }

    // Pastikan tidak ada produk yang tercatat dua kali.
    final productIds = items.map((item) => item.productId).toList();

    if (productIds.toSet().length != productIds.length) {
      throw Exception('Terdapat produk yang duplikat dalam pesanan.');
    }

    final db = await _appDatabase.database;

    await db.transaction((txn) async {
      final now = DateTime.now();
      final nowIso = now.toIso8601String();

      // 1. Ambil transaksi.
      final sales = await txn.query(
        'penjualan',
        where: 'id = ?',
        whereArgs: [saleId],
        limit: 1,
      );

      if (sales.isEmpty) {
        throw Exception('Transaksi tidak ditemukan.');
      }

      final sale = sales.first;

      if (sale['jenis'] != 'pre_order') {
        throw Exception('Hanya transaksi Pre Order yang dapat diedit.');
      }

      // 2. Ambil detail pesanan lama.
      final oldDetails = await txn.query(
        'penjualan_detail',
        where: 'penjualan_id = ?',
        whereArgs: [saleId],
      );

      // Hitung jumlah reservasi lama per produk.
      final Map<int, int> oldQuantities = {};

      for (final detail in oldDetails) {
        final productId = (detail['product_id'] as num).toInt();
        final qty = (detail['qty'] as num).toInt();

        oldQuantities[productId] =
            (oldQuantities[productId] ?? 0) + qty;
      }

      // 3. Hitung total baru dan validasi produk.
      int totalPrice = 0;
      int totalHpp = 0;

      final Map<int, Map<String, dynamic>> productData = {};

      for (final item in items) {
        if (item.qty <= 0) {
          throw Exception('Jumlah ${item.namaProduk} tidak valid.');
        }

        final products = await txn.query(
          'produks',
          columns: [
            'id',
            'nama_produk',
            'stock',
            'hpp',
            'price',
            'is_active',
          ],
          where: 'id = ?',
          whereArgs: [item.productId],
          limit: 1,
        );

        if (products.isEmpty) {
          throw Exception('Produk ${item.namaProduk} tidak ditemukan.');
        }

        final product = products.first;
        final oldQty = oldQuantities[item.productId] ?? 0;
        final stock = (product['stock'] as num).toInt();
        final newQty = item.qty;

        // Produk baru harus aktif.
        if (oldQty == 0 && product['is_active'] != 1) {
          throw Exception('Produk ${item.namaProduk} tidak aktif.');
        }

        // Produk lama yang jumlahnya bertambah harus aktif.
        if (newQty > oldQty && product['is_active'] != 1) {
          throw Exception('Produk ${item.namaProduk} tidak aktif.');
        }

        // Stok tersedia + stok yang sebelumnya direservasi.
        final availableStock = stock + oldQty;

        if (newQty > availableStock) {
          throw Exception(
            'Stok ${item.namaProduk} tidak mencukupi. '
            'Stok tersedia untuk pesanan ini: $availableStock pcs.',
          );
        }

        // Produk lama menggunakan snapshot harga dan HPP.
        // Produk baru menggunakan harga dan HPP terbaru.
        final isExistingProduct = oldQty > 0;

        final effectivePrice = isExistingProduct
            ? item.price
            : (product['price'] as num).toInt();

        final effectiveHpp = isExistingProduct
            ? item.hpp
            : (product['hpp'] as num).toInt();

        if (effectivePrice < 0 || effectiveHpp < 0) {
          throw Exception('Harga atau HPP ${item.namaProduk} tidak valid.');
        }

        final total = effectivePrice * newQty;
        final totalItemHpp = effectiveHpp * newQty;

        totalPrice += total;
        totalHpp += totalItemHpp;

        productData[item.productId] = {
          'price': effectivePrice,
          'hpp': effectiveHpp,
          'discount': 0,
          'total': total,
          'total_hpp': totalItemHpp,
        };
      }

      // 4. Pertahankan diskon transaksi yang sudah tersimpan.
      final discount = (sale['discount'] as num?)?.toInt() ?? 0;

      if (discount < 0 || discount > totalPrice) {
        throw Exception(
          'Diskon transaksi tidak valid untuk total pesanan baru.',
        );
      }

      final finalPrice = totalPrice - discount;

      // 5. Ambil total seluruh pembayaran yang sudah masuk.
      final paymentResult = await txn.rawQuery(
        '''
        SELECT COALESCE(SUM(jumlah_bayar), 0) AS total_bayar
        FROM penjualan_pembayaran
        WHERE penjualan_id = ?
        ''',
        [saleId],
      );

      final totalBayar =
          (paymentResult.first['total_bayar'] as num).toInt();

      // Tidak boleh mengubah tagihan menjadi lebih kecil
      // daripada pembayaran yang sudah diterima.
      if (finalPrice < totalBayar) {
        throw Exception(
          'Edit pesanan ditolak. '
          'Total tagihan baru $finalPrice lebih kecil '
          'daripada pembayaran yang sudah diterima $totalBayar.',
        );
      }

      // 6. Sesuaikan stok berdasarkan selisih reservasi.
      for (final item in items) {
        final productId = item.productId;
        final oldQty = oldQuantities[productId] ?? 0;
        final newQty = item.qty;

        final difference = newQty - oldQty;

        if (difference == 0) continue;

        final productName = item.namaProduk;

        if (difference > 0) {
          // Pesanan bertambah: ambil stok tambahan.
          final updated = await txn.rawUpdate(
            '''
            UPDATE produks
            SET stock = stock - ?, updated_at = ?
            WHERE id = ?
              AND stock >= ?
              AND is_active = 1
            ''',
            [
              difference,
              nowIso,
              productId,
              difference,
            ],
          );

          if (updated != 1) {
            throw Exception(
              'Gagal melakukan reservasi stok $productName.',
            );
          }

          await txn.insert('stock_movements', {
            'product_id': productId,
            'jenis': 'keluar',
            'qty': difference,
            'reference_type': 'penjualan',
            'reference_id': saleId,
            'catatan': 'Penambahan reservasi Pre Order ${sale['invoice']}',
            'tanggal': nowIso,
            'created_at': nowIso,
          });
        } else {
          // Pesanan berkurang: kembalikan stok.
          final releasedQty = -difference;

          await txn.rawUpdate(
            '''
            UPDATE produks
            SET stock = stock + ?, updated_at = ?
            WHERE id = ?
            ''',
            [
              releasedQty,
              nowIso,
              productId,
            ],
          );

          await txn.insert('stock_movements', {
            'product_id': productId,
            'jenis': 'masuk',
            'qty': releasedQty,
            'reference_type': 'penjualan',
            'reference_id': saleId,
            'catatan': 'Pengembalian reservasi Pre Order ${sale['invoice']}',
            'tanggal': nowIso,
            'created_at': nowIso,
          });
        }
      }

      // 7. Produk yang dihapus seluruhnya dari pesanan.
      final newProductIds = items.map((item) => item.productId).toSet();

      for (final entry in oldQuantities.entries) {
        final productId = entry.key;

        if (newProductIds.contains(productId)) continue;

        final releasedQty = entry.value;

        await txn.rawUpdate(
          '''
          UPDATE produks
          SET stock = stock + ?, updated_at = ?
          WHERE id = ?
          ''',
          [
            releasedQty,
            nowIso,
            productId,
          ],
        );

        await txn.insert('stock_movements', {
          'product_id': productId,
          'jenis': 'masuk',
          'qty': releasedQty,
          'reference_type': 'penjualan',
          'reference_id': saleId,
          'catatan': 'Produk dihapus dari Pre Order ${sale['invoice']}',
          'tanggal': nowIso,
          'created_at': nowIso,
        });
      }

      // 8. Perbarui detail produk.
      // Diskon per produk tetap 0.
      // Riwayat pembayaran tidak disentuh.
      await txn.delete(
        'penjualan_detail',
        where: 'penjualan_id = ?',
        whereArgs: [saleId],
      );

      for (final item in items) {
        final data = productData[item.productId]!;

        await txn.insert('penjualan_detail', {
          'penjualan_id': saleId,
          'product_id': item.productId,
          'price': data['price'],
          'qty': item.qty,
          'discount': 0,
          'total': data['total'],
          'total_hpp': data['total_hpp'],
          'created_at': nowIso,
          'updated_at': nowIso,
        });
      }

      // 9. Hitung ulang status pembayaran.
      String paymentStatus = 'belum_bayar';

      if (totalBayar >= finalPrice && finalPrice > 0) {
        paymentStatus = 'lunas';
      } else if (totalBayar > 0) {
        paymentStatus = 'dp';
      }

      // 10. Update transaksi.
      // Diskon transaksi tetap dipertahankan.
      await txn.update(
        'penjualan',
        {
          'total_hpp': totalHpp,
          'total_price': totalPrice,
          'discount': discount,
          'final_price': finalPrice,
          'payment_status': paymentStatus,
          'updated_at': nowIso,
        },
        where: 'id = ?',
        whereArgs: [saleId],
      );
    });
  }


  String _formatInvoiceRupiah(int amount) {
    final digits = amount.toString();
    final formatted = digits.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => '.',
    );
    return 'Rp $formatted';
  }

  String _buildPreOrderInvoice({
    required String invoice,
    required String customerName,
    required String customerPhone,
    required String customerAddress,
    required List<CartItem> items,
    required int totalPrice,
    required double dpPercentage,
    required int dpAmount,
    required List<Map<String, dynamic>> bankAccounts,
  }) {
    final buffer = StringBuffer();
    buffer.writeln('*PELANGGAN*');
    buffer.writeln(customerName);
    buffer.writeln('No. HP: $customerPhone');
    buffer.writeln('Alamat : $customerAddress');
    buffer.writeln();
    buffer.writeln('*INVOICE PRE ORDER #$invoice*');
    buffer.writeln();
    buffer.writeln('*DETAIL PRODUK*');
    buffer.writeln();

    for (final item in items) {
      buffer.writeln('*${item.namaProduk}*');
      buffer.writeln(
        '${item.qty} x ${_formatInvoiceRupiah(item.price)} = ${_formatInvoiceRupiah(item.total)}',
      );
      buffer.writeln();
    }

    buffer.writeln('Total = ${_formatInvoiceRupiah(totalPrice)}');
    final percentageText = dpPercentage == dpPercentage.truncateToDouble()
        ? dpPercentage.toStringAsFixed(0)
        : dpPercentage.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    buffer.writeln('DP $percentageText % = ${_formatInvoiceRupiah(dpAmount)}');
    buffer.writeln();
    buffer.writeln('*REKENING PEMBAYARAN*');

    if (bankAccounts.isEmpty) {
      buffer.writeln('Rekening belum tersedia.');
    } else {
      for (final account in bankAccounts) {
        buffer.writeln();
        buffer.writeln(account['bank_name']);
        buffer.writeln(account['account_number']);
        buffer.writeln('a.n. ${account['account_name']}');
      }
    }
    return buffer.toString().trim();
  }

  Future<String?> getPreOrderInvoice(int saleId) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      'penjualan',
      columns: ['invoice_text'],
      where: 'id = ? AND jenis = ?',
      whereArgs: [saleId, 'pre_order'],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['invoice_text']?.toString();
  }

  Future<int> createSale({
    required List<CartItem> items,
    required String jenis,
    String? customerName,
    String? customerPhone,
    String? customerAddress,
    int invoiceDiscount = 0,
    int initialPayment = 0,
    double dpPercentage = 0,
    String paymentMethod = 'tunai',
    String? note,
    DateTime? saleDate,
    String? initialPaymentProofPath,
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

    if (jenis == 'pre_order') {
      if ((customerName ?? '').trim().isEmpty ||
          (customerPhone ?? '').trim().isEmpty ||
          (customerAddress ?? '').trim().isEmpty) {
        throw Exception('Nama, nomor telepon, dan alamat pelanggan wajib diisi untuk Pre Order.');
      }
      if (dpPercentage <= 0 || dpPercentage > 100) {
        throw Exception('Persentase DP harus lebih dari 0 dan maksimal 100%.');
      }
      // Persentase DP hanya informasi tagihan, bukan uang diterima.
      invoiceDiscount = 0;
      initialPayment = 0;
      note = null;
      initialPaymentProofPath = null;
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
      final dpAmount = jenis == 'pre_order'
          ? (finalPrice * dpPercentage / 100).round()
          : 0;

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

      String? invoiceText;
      if (jenis == 'pre_order') {
        final bankAccounts = await txn.query(
          'bank_accounts',
          where: 'is_active = ?',
          whereArgs: [1],
          orderBy: 'bank_name ASC, account_number ASC',
        );
        invoiceText = _buildPreOrderInvoice(
          invoice: invoice,
          customerName: customerName!.trim(),
          customerPhone: customerPhone!.trim(),
          customerAddress: customerAddress!.trim(),
          items: items,
          totalPrice: finalPrice,
          dpPercentage: dpPercentage,
          dpAmount: dpAmount,
          bankAccounts: bankAccounts,
        );
      }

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
        'dp_percentage': jenis == 'pre_order' ? dpPercentage : 0,
        'dp_amount': dpAmount,
        'invoice_text': invoiceText,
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
          'bukti_pembayaran': initialPaymentProofPath,
          'created_at': nowIso,
        });
      }

      return saleId;
    });
  }
}