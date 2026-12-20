import '../../core/database/app_database.dart';

class ProfileRepository {
  Future<Map<String, dynamic>> getProfile() async {
    final db = await AppDatabase.instance.database;

    final result = await db.query(
      'profile',
      where: 'id = ?',
      whereArgs: [1],
      limit: 1,
    );

    if (result.isEmpty) {
      throw Exception('Data profil toko tidak ditemukan.');
    }

    return result.first;
  }

  Future<void> updateProfile({
    required String namaToko,
    String? alamat,
    String? noHp,
    String? email,
  }) async {
    if (namaToko.trim().isEmpty) {
      throw Exception('Nama toko wajib diisi.');
    }

    final db = await AppDatabase.instance.database;
    final now = DateTime.now().toIso8601String();

    await db.update(
      'profile',
      {
        'nama_toko': namaToko.trim(),
        'alamat': _nullableValue(alamat),
        'no_hp': _nullableValue(noHp),
        'email': _nullableValue(email),
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [1],
    );
  }

  String? _nullableValue(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null;
    }

    return value.trim();
  }
}
