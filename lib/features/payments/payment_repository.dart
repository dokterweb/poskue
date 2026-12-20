import '../../core/database/app_database.dart';

class PaymentRepository {
  final AppDatabase _appDatabase = AppDatabase.instance;

  Future<void> addPayment({
    required int saleId,
    required int amount,
    required String method,
    String? note,
    DateTime? paymentDate,
  }) async {
    if (amount < 1000) {
      throw Exception('Minimal pembayaran adalah Rp1.000.');
    }

    const allowedMethods = [
      'tunai',
      'transfer',
      'qris',
      'lainnya',
    ];

    if (!allowedMethods.contains(method)) {
      throw Exception('Metode pembayaran tidak valid.');
    }

    final db = await _appDatabase.database;

    await db.transaction((txn) async {
      // Ambil transaksi.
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

      // Hitung seluruh pembayaran sebelumnya.
      final paymentResult = await txn.rawQuery(
        '''
        SELECT COALESCE(SUM(jumlah_bayar), 0) AS total_bayar
        FROM penjualan_pembayaran
        WHERE penjualan_id = ?
        ''',
        [saleId],
      );

      final totalBayar =
          paymentResult.first['total_bayar'] as int;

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

      // Simpan pembayaran baru.
      await txn.insert('penjualan_pembayaran', {
        'penjualan_id': saleId,
        'jumlah_bayar': amount,
        'metode_bayar': method,
        'tanggal_bayar': date.toIso8601String(),
        'keterangan': note,
        'created_at': now.toIso8601String(),
      });

      final newTotalBayar = totalBayar + amount;

      String status = 'belum_bayar';

      if (newTotalBayar >= finalPrice && finalPrice > 0) {
        status = 'lunas';
      } else if (newTotalBayar > 0) {
        status = 'dp';
      }

      // Perbarui status transaksi.
      await txn.update(
        'penjualan',
        {
          'payment_status': status,
          'updated_at': now.toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [saleId],
      );
    });
  }
}
