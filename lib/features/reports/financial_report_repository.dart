import '../../core/database/app_database.dart';

class FinancialReportRepository {
  Future<Map<String, dynamic>> getReport({
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    if (startDate.isAfter(endDate)) {
      throw ArgumentError(
        'Tanggal awal tidak boleh melebihi tanggal akhir.',
      );
    }

    final db = await AppDatabase.instance.database;

    String formatDate(DateTime date) {
      final year = date.year.toString().padLeft(4, '0');
      final month = date.month.toString().padLeft(2, '0');
      final day = date.day.toString().padLeft(2, '0');

      return '$year-$month-$day';
    }

    final start = formatDate(startDate);
    final end = formatDate(endDate);

    // 1. Ringkasan penjualan dan HPP.
    final salesResult = await db.rawQuery(
      '''
      SELECT
        COUNT(id) AS jumlah_transaksi,
        COALESCE(SUM(total_price), 0) AS total_price,
        COALESCE(SUM(discount), 0) AS total_discount,
        COALESCE(SUM(final_price), 0) AS total_penjualan,
        COALESCE(SUM(total_hpp), 0) AS total_hpp
      FROM penjualan
      WHERE date(date) BETWEEN date(?) AND date(?)
      ''',
      [start, end],
    );

    final sales = salesResult.first;

    final totalPenjualan =
        (sales['total_penjualan'] as num).toInt();

    final totalHpp =
        (sales['total_hpp'] as num).toInt();

    // 2. Pembayaran masuk berdasarkan tanggal pembayaran.
    // Termasuk pembayaran cicilan transaksi sebelum periode.
    final paymentResult = await db.rawQuery(
      '''
      SELECT
        metode_bayar,
        COALESCE(SUM(jumlah_bayar), 0) AS total
      FROM penjualan_pembayaran
      WHERE date(tanggal_bayar) BETWEEN date(?) AND date(?)
      GROUP BY metode_bayar
      ORDER BY metode_bayar
      ''',
      [start, end],
    );

    final pembayaranPerMetode = <String, int>{};

    var totalPembayaran = 0;

    for (final row in paymentResult) {
      final metode = row['metode_bayar'].toString();
      final jumlah = (row['total'] as num).toInt();

      pembayaranPerMetode[metode] = jumlah;
      totalPembayaran += jumlah;
    }

    // 3. Piutang transaksi dalam periode.
    // Pembayaran dihitung sampai tanggal akhir laporan.
    final receivableResult = await db.rawQuery(
      '''
      SELECT
        COALESCE(
          SUM(
            MAX(
              p.final_price - COALESCE(pay.total_bayar, 0),
              0
            )
          ),
          0
        ) AS total_piutang
      FROM penjualan p
      LEFT JOIN (
        SELECT
          penjualan_id,
          SUM(jumlah_bayar) AS total_bayar
        FROM penjualan_pembayaran
        WHERE date(tanggal_bayar) <= date(?)
        GROUP BY penjualan_id
      ) pay ON pay.penjualan_id = p.id
      WHERE date(p.date) BETWEEN date(?) AND date(?)
      ''',
      [end, start, end],
    );

    final totalPiutang =
        (receivableResult.first['total_piutang'] as num).toInt();

    // 4. Laba kotor.
    final labaKotor = totalPenjualan - totalHpp;

    return {
      'tanggal_mulai': start,
      'tanggal_akhir': end,

      'jumlah_transaksi':
          (sales['jumlah_transaksi'] as num).toInt(),

      'total_price':
          (sales['total_price'] as num).toInt(),

      'total_discount':
          (sales['total_discount'] as num).toInt(),

      'total_penjualan': totalPenjualan,
      'total_hpp': totalHpp,
      'laba_kotor': labaKotor,

      'total_pembayaran': totalPembayaran,
      'pembayaran_per_metode': pembayaranPerMetode,

      'total_piutang': totalPiutang,
    };
  }
}
