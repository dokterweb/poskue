import '../../core/database/app_database.dart';

class PaymentRepository {
  final AppDatabase _appDatabase = AppDatabase.instance;

  static const List<String> _allowedMethods = [
    'tunai',
    'transfer',
    'qris',
    'lainnya',
  ];

  Future<void> addPayment({
    required int saleId,
    required int amount,
    required String method,
    String? note,
    String? proofPath,
    DateTime? paymentDate,
  }) async {
    _validatePayment(amount: amount, method: method);

    final db = await _appDatabase.database;

    await db.transaction((txn) async {
      final sales = await txn.query(
        'penjualan',
        columns: ['id', 'final_price'],
        where: 'id = ?',
        whereArgs: [saleId],
        limit: 1,
      );

      if (sales.isEmpty) {
        throw Exception('Transaksi tidak ditemukan.');
      }

      final finalPrice = sales.first['final_price'] as int;
      final totalBayar = await _getTotalPayment(txn, saleId);
      final sisaTagihan = finalPrice - totalBayar;

      if (sisaTagihan <= 0) {
        throw Exception('Transaksi ini sudah lunas.');
      }

      if (amount > sisaTagihan) {
        throw Exception(
          'Pembayaran melebihi sisa tagihan '
          '(${sisaTagihan.toString()}).',
        );
      }

      final now = DateTime.now();
      final date = paymentDate ?? now;

      await txn.insert('penjualan_pembayaran', {
        'penjualan_id': saleId,
        'jumlah_bayar': amount,
        'metode_bayar': method,
        'tanggal_bayar': date.toIso8601String(),
        'keterangan': note,
        'bukti_pembayaran': proofPath,
        'created_at': now.toIso8601String(),
      });

      await _refreshPaymentStatus(txn, saleId, finalPrice, totalBayar + amount);
    });
  }

  Future<void> updatePayment({
    required int paymentId,
    required int saleId,
    required int amount,
    required String method,
    String? note,
    String? proofPath,
    required DateTime paymentDate,
  }) async {
    _validatePayment(amount: amount, method: method);

    final db = await _appDatabase.database;

    await db.transaction((txn) async {
      final sales = await txn.query(
        'penjualan',
        columns: ['id', 'final_price'],
        where: 'id = ?',
        whereArgs: [saleId],
        limit: 1,
      );

      if (sales.isEmpty) {
        throw Exception('Transaksi tidak ditemukan.');
      }

      final existingPayments = await txn.query(
        'penjualan_pembayaran',
        columns: ['id', 'jumlah_bayar'],
        where: 'id = ? AND penjualan_id = ?',
        whereArgs: [paymentId, saleId],
        limit: 1,
      );

      if (existingPayments.isEmpty) {
        throw Exception('Riwayat pembayaran tidak ditemukan.');
      }

      final finalPrice = sales.first['final_price'] as int;
      final totalAllPayments = await _getTotalPayment(txn, saleId);
      final oldAmount = existingPayments.first['jumlah_bayar'] as int;
      final totalWithoutCurrent = totalAllPayments - oldAmount;
      final newTotal = totalWithoutCurrent + amount;

      if (newTotal > finalPrice) {
        final sisaYangTersedia = finalPrice - totalWithoutCurrent;
        throw Exception(
          'Jumlah pembayaran melebihi sisa tagihan yang tersedia '
          '(${sisaYangTersedia.toString()}).',
        );
      }

      final now = DateTime.now();

      await txn.update(
        'penjualan_pembayaran',
        {
          'jumlah_bayar': amount,
          'metode_bayar': method,
          'tanggal_bayar': paymentDate.toIso8601String(),
          'keterangan': note,
          'bukti_pembayaran': proofPath,
        },
        where: 'id = ? AND penjualan_id = ?',
        whereArgs: [paymentId, saleId],
      );

      await _refreshPaymentStatus(txn, saleId, finalPrice, newTotal, now: now);
    });
  }

  Future<void> deletePayment({
    required int paymentId,
    required int saleId,
  }) async {
    final db = await _appDatabase.database;

    await db.transaction((txn) async {
      final sales = await txn.query(
        'penjualan',
        columns: ['id', 'final_price'],
        where: 'id = ?',
        whereArgs: [saleId],
        limit: 1,
      );

      if (sales.isEmpty) {
        throw Exception('Transaksi tidak ditemukan.');
      }

      final payment = await txn.query(
        'penjualan_pembayaran',
        columns: ['id'],
        where: 'id = ? AND penjualan_id = ?',
        whereArgs: [paymentId, saleId],
        limit: 1,
      );

      if (payment.isEmpty) {
        throw Exception('Riwayat pembayaran tidak ditemukan.');
      }

      await txn.delete(
        'penjualan_pembayaran',
        where: 'id = ? AND penjualan_id = ?',
        whereArgs: [paymentId, saleId],
      );

      final finalPrice = sales.first['final_price'] as int;
      final newTotal = await _getTotalPayment(txn, saleId);

      await _refreshPaymentStatus(txn, saleId, finalPrice, newTotal);
    });
  }

  void _validatePayment({required int amount, required String method}) {
    if (amount < 1000) {
      throw Exception('Minimal pembayaran adalah Rp1.000.');
    }

    if (!_allowedMethods.contains(method)) {
      throw Exception('Metode pembayaran tidak valid.');
    }
  }

  Future<int> _getTotalPayment(dynamic txn, int saleId) async {
    final result = await txn.rawQuery(
      '''
      SELECT COALESCE(SUM(jumlah_bayar), 0) AS total_bayar
      FROM penjualan_pembayaran
      WHERE penjualan_id = ?
      ''',
      [saleId],
    );

    return (result.first['total_bayar'] as num).toInt();
  }

  Future<void> _refreshPaymentStatus(
    dynamic txn,
    int saleId,
    int finalPrice,
    int totalBayar, {
    DateTime? now,
  }) async {
    String status = 'belum_bayar';

    if (totalBayar >= finalPrice && finalPrice > 0) {
      status = 'lunas';
    } else if (totalBayar > 0) {
      status = 'dp';
    }

    await txn.update(
      'penjualan',
      {
        'payment_status': status,
        'updated_at': (now ?? DateTime.now()).toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [saleId],
    );
  }
}
