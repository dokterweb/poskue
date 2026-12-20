import '../../core/database/app_database.dart';

class InventoryRepository {
  Future<List<Map<String, Object?>>> getProducts() async {
    final db = await AppDatabase.instance.database;

    return db.query(
      'produks',
      where: 'is_active = 1',
      orderBy: 'nama_produk COLLATE NOCASE ASC',
    );
  }

  Future<List<Map<String, Object?>>> getHistory() async {
    final db = await AppDatabase.instance.database;

    return db.rawQuery('''
      SELECT
        sm.*,
        p.nama_produk
      FROM stock_movements sm
      INNER JOIN produks p ON p.id = sm.product_id
      ORDER BY sm.tanggal DESC, sm.id DESC
    ''');
  }

  Future<Map<String, int>> getSummary() async {
    final db = await AppDatabase.instance.database;

    final result = await db.rawQuery('''
      SELECT
        COUNT(*) AS total_produk,
        COALESCE(SUM(stock), 0) AS total_stok
      FROM produks
      WHERE is_active = 1
    ''');

    return {
      'total_produk': result.first['total_produk'] as int,
      'total_stok': result.first['total_stok'] as int,
    };
  }
}
