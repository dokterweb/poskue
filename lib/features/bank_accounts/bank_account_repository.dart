import '../../core/database/app_database.dart';
import 'bank_account.dart';

class BankAccountRepository {
  static const String _table = 'bank_accounts';

  Future<List<BankAccount>> getAll() async {
    final db = await AppDatabase.instance.database;

    final result = await db.query(_table, orderBy: 'bank_name ASC');

    return result.map((e) => BankAccount.fromMap(e)).toList();
  }

  Future<List<BankAccount>> getActive() async {
    final db = await AppDatabase.instance.database;

    final result = await db.query(
      _table,
      where: 'is_active = ?',
      whereArgs: [1],
      orderBy: 'bank_name ASC',
    );

    return result.map((e) => BankAccount.fromMap(e)).toList();
  }

  Future<BankAccount?> getById(int id) async {
    final db = await AppDatabase.instance.database;

    final result = await db.query(
      _table,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (result.isEmpty) return null;

    return BankAccount.fromMap(result.first);
  }

  Future<int> insert(BankAccount account) async {
    final db = await AppDatabase.instance.database;
    final now = DateTime.now().toIso8601String();

    final data = account.toMap();
    data['created_at'] = now;
    data['updated_at'] = now;

    return db.insert(_table, data);
  }

  Future<int> update(BankAccount account) async {
    if (account.id == null) {
      throw ArgumentError('ID rekening tidak boleh kosong.');
    }

    final db = await AppDatabase.instance.database;

    final data = account.toMap();
    data['updated_at'] = DateTime.now().toIso8601String();

    return db.update(_table, data, where: 'id = ?', whereArgs: [account.id]);
  }

  Future<int> setActive(int id, bool isActive) async {
    final db = await AppDatabase.instance.database;

    return db.update(
      _table,
      {
        'is_active': isActive ? 1 : 0,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> delete(int id) async {
    final db = await AppDatabase.instance.database;

    return db.delete(_table, where: 'id = ?', whereArgs: [id]);
  }
}
