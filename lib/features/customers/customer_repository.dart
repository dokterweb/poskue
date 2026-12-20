import '../../core/database/app_database.dart';

class CustomerRepository {
  final AppDatabase _appDatabase = AppDatabase.instance;

  String _normalizePhone(String phone) {
    return phone.replaceAll(RegExp(r'[^0-9]'), '');
  }

  Future<List<Map<String, dynamic>>> getCustomers({
    String keyword = '',
  }) async {
    final db = await _appDatabase.database;
    final search = keyword.trim();

    return db.rawQuery(
      '''
      SELECT
        c.*,
        COUNT(p.id) AS total_transaksi
      FROM customers c
      LEFT JOIN penjualan p ON p.customer_id = c.id
      WHERE
        c.nama_customer LIKE ?
        OR COALESCE(c.phone, '') LIKE ?
      GROUP BY c.id
      ORDER BY c.nama_customer COLLATE NOCASE ASC
      ''',
      ['%$search%', '%$search%'],
    );
  }

  Future<void> saveCustomer({
    int? id,
    required String nama,
    String? phone,
    String? address,
  }) async {
    final db = await _appDatabase.database;

    final name = nama.trim();
    final phoneValue = phone?.trim() ?? '';
    final addressValue = address?.trim() ?? '';

    if (name.isEmpty) {
      throw Exception('Nama customer wajib diisi.');
    }

    if (phoneValue.isNotEmpty) {
      final normalizedPhone = _normalizePhone(phoneValue);

      if (normalizedPhone.isEmpty) {
        throw Exception('Nomor HP tidak valid.');
      }

      final existingCustomers = await db.query(
        'customers',
        columns: ['id', 'phone'],
        where: 'phone IS NOT NULL AND phone != ?',
        whereArgs: [''],
      );

      for (final customer in existingCustomers) {
        final savedPhone = customer['phone']?.toString() ?? '';

        if (_normalizePhone(savedPhone) == normalizedPhone &&
            customer['id'] != id) {
          throw Exception('Nomor HP sudah digunakan customer lain.');
        }
      }
    }

    final now = DateTime.now().toIso8601String();

    if (id == null) {
      await db.insert('customers', {
        'nama_customer': name,
        'phone': phoneValue.isEmpty ? null : phoneValue,
        'address': addressValue.isEmpty ? null : addressValue,
        'created_at': now,
        'updated_at': now,
      });
    } else {
      final updated = await db.update(
        'customers',
        {
          'nama_customer': name,
          'phone': phoneValue.isEmpty ? null : phoneValue,
          'address': addressValue.isEmpty ? null : addressValue,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [id],
      );

      if (updated == 0) {
        throw Exception('Customer tidak ditemukan.');
      }
    }
  }

  Future<void> deleteCustomer(int id) async {
    final db = await _appDatabase.database;

    await db.transaction((txn) async {
      final customers = await txn.query(
        'customers',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );

      if (customers.isEmpty) {
        throw Exception('Customer tidak ditemukan.');
      }

      final sales = await txn.rawQuery(
        '''
        SELECT COUNT(*) AS total
        FROM penjualan
        WHERE customer_id = ?
        ''',
        [id],
      );

      final totalTransaksi =
          (sales.first['total'] as num).toInt();

      if (totalTransaksi > 0) {
        throw Exception(
          'Customer memiliki riwayat transaksi dan tidak dapat dihapus.',
        );
      }

      await txn.delete(
        'customers',
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }
}
