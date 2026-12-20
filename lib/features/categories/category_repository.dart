import '../../core/database/app_database.dart';

class CategoryRepository {
  Future<List<Map<String, Object?>>> getAll() async {
    final db = await AppDatabase.instance.database;

    return await db.query(
      'categories',
      orderBy: 'nama_kategori COLLATE NOCASE ASC',
    );
  }

  Future<int> create(String namaKategori) async {
    final db = await AppDatabase.instance.database;
    final now = DateTime.now().toIso8601String();

    return await db.insert('categories', {
      'nama_kategori': namaKategori.trim(),
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<int> update(int id, String namaKategori) async {
    final db = await AppDatabase.instance.database;

    return await db.update(
      'categories',
      {
        'nama_kategori': namaKategori.trim(),
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> delete(int id) async {
    final db = await AppDatabase.instance.database;

    return await db.delete(
      'categories',
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
