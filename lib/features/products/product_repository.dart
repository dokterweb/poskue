import '../../core/database/app_database.dart';

class ProductRepository {
  Future<List<Map<String, Object?>>> getAll({
    String keyword = '',
    bool activeOnly = true,
  }) async {
    final db = await AppDatabase.instance.database;

    final conditions = <String>[];
    final args = <Object?>[];

    if (activeOnly) {
      conditions.add('p.is_active = 1');
    }

    if (keyword.trim().isNotEmpty) {
      conditions.add('''
        (
          p.nama_produk LIKE ?
          OR p.barcode LIKE ?
        )
      ''');

      args.addAll(['%${keyword.trim()}%', '%${keyword.trim()}%']);
    }

    return db.rawQuery('''
      SELECT
        p.*,
        c.nama_kategori
      FROM produks p
      LEFT JOIN categories c ON c.id = p.category_id
      ${conditions.isNotEmpty ? 'WHERE ${conditions.join(' AND ')}' : ''}
      ORDER BY p.nama_produk COLLATE NOCASE ASC
    ''', args);
  }

  Future<List<Map<String, Object?>>> getCategories() async {
    final db = await AppDatabase.instance.database;

    return db.query('categories', orderBy: 'nama_kategori COLLATE NOCASE ASC');
  }

  Future<int> create({
    required String namaProduk,
    required String? barcode,
    required int? categoryId,
    required int hpp,
    required int price,
    required int stock,
    String? gambarProduk,
  }) async {
    final db = await AppDatabase.instance.database;

    return db.transaction((txn) async {
      final now = DateTime.now().toIso8601String();

      final productId = await txn.insert('produks', {
        'nama_produk': namaProduk.trim(),
        'barcode': barcode?.trim().isEmpty == true ? null : barcode?.trim(),
        'category_id': categoryId,
        'hpp': hpp,
        'price': price,
        'stock': stock,
        'gambar_produk': gambarProduk,
        'is_active': 1,
        'created_at': now,
        'updated_at': now,
      });

      // Catat stok awal sebagai stok masuk.
      if (stock > 0) {
        await txn.insert('stock_movements', {
          'product_id': productId,
          'jenis': 'masuk',
          'qty': stock,
          'reference_type': 'manual',
          'reference_id': null,
          'catatan': 'Stok awal produk',
          'tanggal': now,
          'created_at': now,
        });
      }

      return productId;
    });
  }

  Future<int> update({
    required int id,
    required String namaProduk,
    required String? barcode,
    required int? categoryId,
    required int hpp,
    required int price,
    String? gambarProduk,
  }) async {
    final db = await AppDatabase.instance.database;

    return db.update(
      'produks',
      {
        'nama_produk': namaProduk.trim(),
        'barcode': barcode?.trim().isEmpty == true ? null : barcode?.trim(),
        'category_id': categoryId,
        'hpp': hpp,
        'price': price,
        'gambar_produk': gambarProduk,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deactivate(int id) async {
    final db = await AppDatabase.instance.database;

    return db.update(
      'produks',
      {'is_active': 0, 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
