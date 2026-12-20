import '../../core/database/app_database.dart';

class ProductionRepository {
  Future<List<Map<String, Object?>>> getProducts() async {
    final db = await AppDatabase.instance.database;

    return db.query(
      'produks',
      where: 'is_active = 1',
      orderBy: 'nama_produk COLLATE NOCASE ASC',
    );
  }

  Future<int> createProduction({
    required int productId,
    required int qty,
    required DateTime productionDate,
    String? catatan,
  }) async {
    if (qty <= 0) {
      throw Exception('Jumlah produksi harus lebih dari 0');
    }

    final db = await AppDatabase.instance.database;

    return db.transaction((txn) async {
      final products = await txn.query(
        'produks',
        columns: ['id', 'is_active'],
        where: 'id = ?',
        whereArgs: [productId],
        limit: 1,
      );

      if (products.isEmpty || products.first['is_active'] != 1) {
        throw Exception('Produk tidak ditemukan atau tidak aktif');
      }

      final now = DateTime.now().toIso8601String();
      final tanggal = productionDate.toIso8601String();

      final nomorProduksi =
          'PRD-${DateTime.now().millisecondsSinceEpoch}';

      final productionId = await txn.insert('produksi', {
        'nomor_produksi': nomorProduksi,
        'tanggal': tanggal,
        'catatan': catatan,
        'created_at': now,
        'updated_at': now,
      });

      await txn.rawUpdate(
        '''
        UPDATE produks
        SET stock = stock + ?, updated_at = ?
        WHERE id = ?
        ''',
        [qty, now, productId],
      );

      await txn.insert('stock_movements', {
        'product_id': productId,
        'jenis': 'masuk',
        'qty': qty,
        'reference_type': 'produksi',
        'reference_id': productionId,
        'catatan': catatan ?? 'Produksi selesai',
        'tanggal': tanggal,
        'created_at': now,
      });

      return productionId;
    });
  }

  Future<void> updateProduction({
    required int productionId,
    required int qty,
    required DateTime productionDate,
    String? catatan,
  }) async {
    if (qty <= 0) {
      throw Exception('Jumlah produksi harus lebih dari 0');
    }

    final db = await AppDatabase.instance.database;

    await db.transaction((txn) async {
      final records = await txn.rawQuery('''
        SELECT
          pr.id,
          sm.id AS movement_id,
          sm.product_id,
          sm.qty AS old_qty
        FROM produksi pr
        INNER JOIN stock_movements sm
          ON sm.reference_id = pr.id
          AND sm.reference_type = 'produksi'
        WHERE pr.id = ?
      ''', [productionId]);

      if (records.isEmpty) {
        throw Exception('Data produksi tidak ditemukan');
      }

      final record = records.first;

      final productId = record['product_id'] as int;
      final movementId = record['movement_id'] as int;
      final oldQty = record['old_qty'] as int;

      final difference = qty - oldQty;
      final now = DateTime.now().toIso8601String();
      final tanggal = productionDate.toIso8601String();

      if (difference > 0) {
        await txn.rawUpdate(
          '''
          UPDATE produks
          SET stock = stock + ?, updated_at = ?
          WHERE id = ?
          ''',
          [difference, now, productId],
        );
      } else if (difference < 0) {
        final affected = await txn.rawUpdate(
          '''
          UPDATE produks
          SET stock = stock - ?, updated_at = ?
          WHERE id = ? AND stock >= ?
          ''',
          [-difference, now, productId, -difference],
        );

        if (affected != 1) {
          throw Exception(
            'Jumlah produksi tidak bisa dikurangi karena '
            'sebagian stok sudah digunakan atau terjual.',
          );
        }
      }

      await txn.update(
        'produksi',
        {
          'tanggal': tanggal,
          'catatan': catatan,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [productionId],
      );

      await txn.update(
        'stock_movements',
        {
          'qty': qty,
          'tanggal': tanggal,
          'catatan': catatan ?? 'Produksi selesai',
        },
        where: 'id = ?',
        whereArgs: [movementId],
      );
    });
  }

  Future<void> deleteProduction(int productionId) async {
    final db = await AppDatabase.instance.database;

    await db.transaction((txn) async {
      final records = await txn.rawQuery('''
        SELECT
          sm.id AS movement_id,
          sm.product_id,
          sm.qty
        FROM produksi pr
        INNER JOIN stock_movements sm
          ON sm.reference_id = pr.id
          AND sm.reference_type = 'produksi'
        WHERE pr.id = ?
      ''', [productionId]);

      if (records.isEmpty) {
        throw Exception('Data produksi tidak ditemukan');
      }

      final record = records.first;

      final productId = record['product_id'] as int;
      final movementId = record['movement_id'] as int;
      final qty = record['qty'] as int;

      final now = DateTime.now().toIso8601String();

      final affected = await txn.rawUpdate(
        '''
        UPDATE produks
        SET stock = stock - ?, updated_at = ?
        WHERE id = ? AND stock >= ?
        ''',
        [qty, now, productId, qty],
      );

      if (affected != 1) {
        throw Exception(
          'Produksi tidak bisa dihapus karena sebagian '
          'stok sudah digunakan atau terjual.',
        );
      }

      await txn.delete(
        'stock_movements',
        where: 'id = ?',
        whereArgs: [movementId],
      );

      await txn.delete(
        'produksi',
        where: 'id = ?',
        whereArgs: [productionId],
      );
    });
  }

  Future<List<Map<String, Object?>>> getHistory() async {
    final db = await AppDatabase.instance.database;

    return db.rawQuery('''
      SELECT
        pr.id AS production_id,
        pr.nomor_produksi,
        pr.tanggal,
        pr.catatan,
        sm.id AS movement_id,
        sm.qty,
        sm.product_id,
        p.nama_produk
      FROM produksi pr
      INNER JOIN stock_movements sm
        ON sm.reference_id = pr.id
        AND sm.reference_type = 'produksi'
      INNER JOIN produks p
        ON p.id = sm.product_id
      ORDER BY pr.tanggal DESC, pr.id DESC
    ''');
  }
}
