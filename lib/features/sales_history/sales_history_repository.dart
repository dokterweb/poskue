import '../../core/database/app_database.dart';

class SalesHistoryRepository {
  final AppDatabase _appDatabase = AppDatabase.instance;

  Future<List<Map<String, dynamic>>> getSales({
    String keyword = '',
    String jenis = 'semua',
  }) async {
    final db = await _appDatabase.database;

    final conditions = <String>[];
    final args = <Object?>[];

    if (keyword.trim().isNotEmpty) {
      conditions.add('''
        (
          p.invoice LIKE ?
          OR COALESCE(c.nama_customer, '') LIKE ?
          OR COALESCE(c.phone, '') LIKE ?
        )
      ''');

      final search = '%${keyword.trim()}%';
      args.addAll([search, search, search]);
    }

    if (jenis != 'semua') {
      conditions.add('p.jenis = ?');
      args.add(jenis);
    }

    final whereClause = conditions.isEmpty
        ? ''
        : 'WHERE ${conditions.join(' AND ')}';

    return db.rawQuery('''
      SELECT
        p.id,
        p.invoice,
        p.jenis,
        p.total_hpp,
        p.total_price,
        p.discount,
        p.final_price,
        p.date,
        p.payment_status,
        p.customer_id,
        COALESCE(c.nama_customer, 'Pelanggan Umum') AS nama_customer,
        COALESCE(c.phone, '') AS phone,
        COALESCE(
          (SELECT SUM(pp.jumlah_bayar)
           FROM penjualan_pembayaran pp
           WHERE pp.penjualan_id = p.id),
          0
        ) AS total_bayar
      FROM penjualan p
      LEFT JOIN customers c ON c.id = p.customer_id
      $whereClause
      ORDER BY p.date DESC, p.id DESC
    ''', args);
  }

  Future<Map<String, dynamic>?> getSaleDetail(int saleId) async {
    final db = await _appDatabase.database;

    final sales = await db.rawQuery('''
      SELECT
        p.*,
        COALESCE(c.nama_customer, 'Pelanggan Umum') AS nama_customer,
        COALESCE(c.phone, '') AS phone,
        COALESCE(c.address, '') AS address
      FROM penjualan p
      LEFT JOIN customers c ON c.id = p.customer_id
      WHERE p.id = ?
      LIMIT 1
    ''', [saleId]);

    if (sales.isEmpty) return null;

    final details = await db.rawQuery('''
      SELECT
        pd.id,
        pd.product_id,
        pd.price,
        pd.qty,
        pd.discount,
        pd.total,
        pd.total_hpp,
        COALESCE(pr.nama_produk, 'Produk tidak ditemukan') AS nama_produk
      FROM penjualan_detail pd
      LEFT JOIN produks pr ON pr.id = pd.product_id
      WHERE pd.penjualan_id = ?
      ORDER BY pd.id ASC
    ''', [saleId]);

    final payments = await db.query(
      'penjualan_pembayaran',
      where: 'penjualan_id = ?',
      whereArgs: [saleId],
      orderBy: 'tanggal_bayar ASC, id ASC',
    );

    final totalBayar = payments.fold<int>(
      0,
      (sum, payment) => sum + (payment['jumlah_bayar'] as int),
    );

    return {
      'sale': sales.first,
      'details': details,
      'payments': payments,
      'total_bayar': totalBayar,
      'sisa_tagihan':
          (sales.first['final_price'] as int) - totalBayar,
    };
  }

  Future<void> refreshPaymentStatus(int saleId) async {
    final db = await _appDatabase.database;

    await db.transaction((txn) async {
      final sales = await txn.query(
        'penjualan',
        columns: ['final_price'],
        where: 'id = ?',
        whereArgs: [saleId],
        limit: 1,
      );

      if (sales.isEmpty) {
        throw Exception('Transaksi tidak ditemukan.');
      }

      final payments = await txn.rawQuery(
        '''
        SELECT COALESCE(SUM(jumlah_bayar), 0) AS total_bayar
        FROM penjualan_pembayaran
        WHERE penjualan_id = ?
        ''',
        [saleId],
      );

      final finalPrice = sales.first['final_price'] as int;
      final totalBayar = payments.first['total_bayar'] as int;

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
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [saleId],
      );
    });
  }
}
