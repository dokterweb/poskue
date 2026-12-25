import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../database/app_database.dart';

class ResetDataService {
  /// Menghapus seluruh data POS kecuali profil toko.
  ///
  /// Riwayat backup dan file ZIP tidak disentuh.
  static Future<void> resetAllData() async {
    final db = await AppDatabase.instance.database;

    // Tabel dihapus berdasarkan urutan relasi foreign key.
    const tablesToClear = [
      'stock_movements',
      'penjualan_detail',
      'penjualan_pembayaran',
      'penjualan',
      'produksi',
      'produks',
      'categories',
      'customers',
    ];

    await db.transaction((txn) async {
      // Hapus data operasional dan master.
      for (final table in tablesToClear) {
        await txn.delete(table);
      }

      // Reset nomor AUTOINCREMENT agar dimulai kembali dari 1.
      await txn.rawDelete('''
        DELETE FROM sqlite_sequence
        WHERE name IN (
          'stock_movements',
          'penjualan',
          'produksi',
          'penjualan_detail',
          'penjualan_pembayaran',
          'produks',
          'categories',
          'customers'
        )
        ''');

      // Pastikan profil toko tetap tersedia.
      final profile = await txn.query(
        'profile',
        where: 'id = ?',
        whereArgs: [1],
        limit: 1,
      );

      if (profile.isEmpty) {
        throw Exception('Profil toko tidak ditemukan. Reset dibatalkan.');
      }
    });

    // Hapus media setelah transaksi database berhasil.
    await _deleteMediaDirectory('products');
    await _deleteMediaDirectory('payment_proofs');
  }

  static Future<void> _deleteMediaDirectory(String directoryName) async {
    final documentsDir = await getApplicationDocumentsDirectory();

    final directory = Directory(p.join(documentsDir.path, directoryName));

    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  }
}
