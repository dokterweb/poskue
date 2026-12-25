import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../database/app_database.dart';

import 'package:sqflite/sqflite.dart';

class BackupService {
  static const String backupFormat = 'pos_kue_universal';
  static const int backupFormatVersion = 1;
  static const int databaseVersion = 4;

  /// Membuat file ZIP backup seluruh data POS.
  ///
  /// Isi backup:
  /// - manifest.json
  /// - database.sqlite
  /// - media/products/
  /// - media/payment_proofs/
  static Future<File> createBackup(Database database) async {
    File? snapshotFile;

    try {
      final documentsDir = await getApplicationDocumentsDirectory();
      final tempDir = await getTemporaryDirectory();

      final timestamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .replaceAll('.', '-');

      final snapshotPath = p.join(
        tempDir.path,
        'pos_kue_snapshot_$timestamp.sqlite',
      );

      final zipPath = p.join(tempDir.path, 'backup_pos_kue_$timestamp.zip');

      snapshotFile = File(snapshotPath);

      // Hapus snapshot lama jika kebetulan memiliki nama sama.
      if (await snapshotFile.exists()) {
        await snapshotFile.delete();
      }

      // Membuat snapshot SQLite yang konsisten.
      // VACUUM INTO juga menangani data yang masih berada di WAL.
      final escapedPath = snapshotPath.replaceAll("'", "''");

      await database.execute("VACUUM INTO '$escapedPath'");

      if (!await snapshotFile.exists()) {
        throw Exception('Gagal membuat snapshot database.');
      }

      final archive = Archive();

      // 1. Masukkan database.
      final databaseBytes = await snapshotFile.readAsBytes();

      archive.addFile(
        ArchiveFile('database.sqlite', databaseBytes.length, databaseBytes),
      );

      // 2. Masukkan foto produk.
      await _addDirectoryToArchive(
        archive: archive,
        directory: Directory(p.join(documentsDir.path, 'products')),
        archivePrefix: 'media/products',
      );

      // 3. Masukkan bukti pembayaran.
      await _addDirectoryToArchive(
        archive: archive,
        directory: Directory(p.join(documentsDir.path, 'payment_proofs')),
        archivePrefix: 'media/payment_proofs',
      );

      // 4. Masukkan manifest.
      final manifest = {
        'backup_format': backupFormat,
        'backup_format_version': backupFormatVersion,
        'application': 'POS Kue',
        'application_version': '1.0.0',
        'database_version': databaseVersion,
        'modules': ['pos'],
        'created_at': DateTime.now().toIso8601String(),
        'includes_media': true,
      };

      final manifestJson = const JsonEncoder.withIndent('  ').convert(manifest);

      archive.addFile(ArchiveFile.string('manifest.json', manifestJson));

      // 5. Encode menjadi ZIP.
      final zipBytes = ZipEncoder().encode(archive);

      if (zipBytes.isEmpty) {
        throw Exception('File ZIP backup gagal dibuat.');
      }

      final zipFile = File(zipPath);

      await zipFile.writeAsBytes(zipBytes, flush: true);

      return zipFile;
    } catch (e) {
      throw Exception('Gagal membuat backup: $e');
    } finally {
      // Snapshot sementara tidak perlu disimpan.
      if (snapshotFile != null && await snapshotFile.exists()) {
        await snapshotFile.delete();
      }
    }
  }

  /// Memasukkan seluruh file dalam direktori ke dalam ZIP.
  static Future<void> _addDirectoryToArchive({
    required Archive archive,
    required Directory directory,
    required String archivePrefix,
  }) async {
    if (!await directory.exists()) {
      return;
    }

    await for (final entity in directory.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is! File) {
        continue;
      }

      final relativePath = p.relative(entity.path, from: directory.path);

      final archivePath = p.posix.join(
        archivePrefix,
        relativePath.split(p.separator).join('/'),
      );

      final bytes = await entity.readAsBytes();

      archive.addFile(ArchiveFile(archivePath, bytes.length, bytes));
    }
  }

  /// Memeriksa apakah file merupakan backup POS Kue yang valid.
  static Future<Map<String, dynamic>> validateBackup(File zipFile) async {
    if (!await zipFile.exists()) {
      throw Exception('File backup tidak ditemukan.');
    }

    final bytes = await zipFile.readAsBytes();

    final archive = ZipDecoder().decodeBytes(
      bytes,
      verify: true,
      throwOnError: true,
    );

    final files = <String, ArchiveFile>{};

    for (final file in archive.files) {
      if (!file.isFile) continue;

      final normalized = p.posix.normalize(file.name);

      if (normalized.startsWith('/') ||
          normalized == '..' ||
          normalized.startsWith('../') ||
          normalized != file.name) {
        throw Exception('Struktur ZIP tidak aman.');
      }

      if (files.containsKey(normalized)) {
        throw Exception('Terdapat file duplikat dalam ZIP.');
      }

      files[normalized] = file;
    }

    final manifestFile = files['manifest.json'];
    final databaseFile = files['database.sqlite'];

    if (manifestFile == null || databaseFile == null) {
      throw Exception(
        'Backup tidak lengkap. Manifest atau database tidak ditemukan.',
      );
    }

    final manifestBytes = manifestFile.readBytes();

    if (manifestBytes == null) {
      throw Exception('Manifest tidak dapat dibaca.');
    }

    final manifest = jsonDecode(utf8.decode(manifestBytes));

    if (manifest is! Map<String, dynamic>) {
      throw Exception('Format manifest tidak valid.');
    }

    if (manifest['backup_format'] != backupFormat) {
      throw Exception('Format backup tidak dikenal.');
    }

    if (manifest['backup_format_version'] != backupFormatVersion) {
      throw Exception('Versi format backup tidak didukung.');
    }

    if (manifest['database_version'] != databaseVersion) {
      throw Exception(
        'Versi database backup tidak kompatibel. '
        'Diperlukan versi $databaseVersion.',
      );
    }

    final modules = manifest['modules'];

    if (modules is! List || !modules.contains('pos')) {
      throw Exception('Backup tidak berisi modul POS.');
    }

    if (databaseFile.size <= 0) {
      throw Exception('Database backup kosong.');
    }

    return manifest;
  }

  /// Melakukan restore database dan media dari file ZIP.
  ///
  /// Backup pengaman database dan media lama dipertahankan
  /// di folder restore_safety_... setelah proses selesai.
  static Future<void> restoreBackup(File zipFile) async {
    final documentsDir = await getApplicationDocumentsDirectory();
    final tempDir = await getTemporaryDirectory();

    final timestamp = DateTime.now().microsecondsSinceEpoch.toString();

    final stagingDir = Directory(
      p.join(tempDir.path, 'pos_restore_$timestamp'),
    );

    final safetyDir = Directory(
      p.join(documentsDir.path, 'restore_safety_$timestamp'),
    );

    final productsDir = Directory(p.join(documentsDir.path, 'products'));

    final proofsDir = Directory(p.join(documentsDir.path, 'payment_proofs'));

    final stagedProductsDir = Directory(p.join(stagingDir.path, 'products'));

    final stagedProofsDir = Directory(
      p.join(stagingDir.path, 'payment_proofs'),
    );

    final safetyProductsDir = Directory(
      p.join(safetyDir.path, 'products_backup'),
    );

    final safetyProofsDir = Directory(
      p.join(safetyDir.path, 'payment_proofs_backup'),
    );

    final safetyDatabasePath = p.join(safetyDir.path, 'database.sqlite');

    final stagedDatabasePath = p.join(stagingDir.path, 'database.sqlite');

    // Database aktif.
    final activeDb = await AppDatabase.instance.database;
    final databasePath = activeDb.path;

    final activeDatabaseFile = File(databasePath);

    var safetyDatabaseCreated = false;
    var safetyProductsCreated = false;
    var safetyProofsCreated = false;

    var databaseReplacementStarted = false;
    var productsReplacementStarted = false;
    var proofsReplacementStarted = false;

    try {
      // =====================================================
      // 1. VALIDASI BACKUP
      // =====================================================

      await validateBackup(zipFile);

      await stagingDir.create(recursive: true);
      await safetyDir.create(recursive: true);

      // Pastikan direktori staging tersedia meskipun ZIP
      // tidak memiliki file media.
      await stagedProductsDir.create(recursive: true);
      await stagedProofsDir.create(recursive: true);

      // =====================================================
      // 2. EKSTRAK ZIP KE STAGING
      // =====================================================

      final archive = ZipDecoder().decodeBytes(
        await zipFile.readAsBytes(),
        verify: true,
        throwOnError: true,
      );

      final extractedProducts = <String>{};
      final extractedProofs = <String>{};

      for (final entry in archive.files) {
        if (!entry.isFile) continue;

        final entryName = entry.name;
        final normalized = p.posix.normalize(entryName);

        // Cegah path traversal dan path yang tidak aman.
        if (entryName.contains('\\') ||
            entryName.contains(':') ||
            normalized.startsWith('/') ||
            normalized == '..' ||
            normalized.startsWith('../') ||
            normalized != entryName) {
          throw Exception('Ditemukan path file tidak aman: $entryName');
        }

        final content = entry.readBytes();

        if (content == null) {
          throw Exception('Gagal membaca file backup: $entryName');
        }

        if (entryName == 'database.sqlite') {
          await File(stagedDatabasePath).writeAsBytes(content, flush: true);
        } else if (entryName.startsWith('media/products/')) {
          final relativePath = entryName.substring('media/products/'.length);

          if (relativePath.isEmpty) {
            throw Exception('Path gambar produk tidak valid.');
          }

          final output = File(p.join(stagedProductsDir.path, relativePath));

          await output.parent.create(recursive: true);

          await output.writeAsBytes(content, flush: true);

          extractedProducts.add(relativePath);
        } else if (entryName.startsWith('media/payment_proofs/')) {
          final relativePath = entryName.substring(
            'media/payment_proofs/'.length,
          );

          if (relativePath.isEmpty) {
            throw Exception('Path bukti pembayaran tidak valid.');
          }

          final output = File(p.join(stagedProofsDir.path, relativePath));

          await output.parent.create(recursive: true);

          await output.writeAsBytes(content, flush: true);

          extractedProofs.add(relativePath);
        }
      }

      final stagedDatabaseFile = File(stagedDatabasePath);

      if (!await stagedDatabaseFile.exists()) {
        throw Exception('Database dalam backup tidak ditemukan.');
      }

      // =====================================================
      // 3. VALIDASI DATABASE STAGING DAN REFERENSI MEDIA
      // =====================================================

      final stagedDb = await openDatabase(
        stagedDatabasePath,
        version: databaseVersion,
        readOnly: false,
        onConfigure: (database) async {
          await database.execute('PRAGMA foreign_keys = ON');
        },
      );

      try {
        final integrity = await stagedDb.rawQuery('PRAGMA integrity_check');

        if (integrity.isEmpty || integrity.first.values.first != 'ok') {
          throw Exception('Integritas database backup bermasalah.');
        }

        await _validateRequiredTables(stagedDb);

        // Pastikan tidak ada foreign key yang rusak.
        final foreignKeyErrors = await stagedDb.rawQuery(
          'PRAGMA foreign_key_check',
        );

        if (foreignKeyErrors.isNotEmpty) {
          throw Exception(
            'Database backup memiliki relasi foreign key yang tidak valid.',
          );
        }

        // Perbarui path gambar produk.
        await stagedDb.transaction((txn) async {
          final products = await txn.query(
            'produks',
            columns: ['id', 'gambar_produk'],
          );

          for (final product in products) {
            final oldPath = product['gambar_produk'] as String?;

            if (oldPath == null || oldPath.isEmpty) {
              continue;
            }

            // ImageService menyimpan gambar langsung di folder products.
            // Gunakan nama file untuk kompatibilitas lintas perangkat.
            final filename = p.basename(oldPath);

            if (filename.isEmpty || !extractedProducts.contains(filename)) {
              throw Exception(
                'Gambar produk tidak ditemukan dalam backup: $filename',
              );
            }

            final restoredPath = p.join(productsDir.path, filename);

            await txn.update(
              'produks',
              {'gambar_produk': restoredPath},
              where: 'id = ?',
              whereArgs: [product['id']],
            );
          }

          // Perbarui path bukti pembayaran.
          final payments = await txn.query(
            'penjualan_pembayaran',
            columns: ['id', 'bukti_pembayaran'],
          );

          for (final payment in payments) {
            final oldPath = payment['bukti_pembayaran'] as String?;

            if (oldPath == null || oldPath.isEmpty) {
              continue;
            }

            final filename = p.basename(oldPath);

            if (filename.isEmpty || !extractedProofs.contains(filename)) {
              throw Exception(
                'Bukti pembayaran tidak ditemukan dalam backup: $filename',
              );
            }

            final restoredPath = p.join(proofsDir.path, filename);

            await txn.update(
              'penjualan_pembayaran',
              {'bukti_pembayaran': restoredPath},
              where: 'id = ?',
              whereArgs: [payment['id']],
            );
          }
        });
      } finally {
        await stagedDb.close();
      }

      // =====================================================
      // 4. BUAT BACKUP PENGAMAN DATABASE LAMA
      // =====================================================

      // Pastikan perubahan WAL ditulis sebelum snapshot.
      await activeDb.rawQuery('PRAGMA wal_checkpoint(FULL)');

      final escapedSafetyPath = safetyDatabasePath.replaceAll("'", "''");

      await activeDb.execute("VACUUM INTO '$escapedSafetyPath'");

      if (!await File(safetyDatabasePath).exists()) {
        throw Exception('Gagal membuat backup pengaman database lama.');
      }

      safetyDatabaseCreated = true;

      // =====================================================
      // 5. BACKUP PENGAMAN MEDIA LAMA
      // =====================================================

      await _copyDirectory(productsDir, safetyProductsDir);

      safetyProductsCreated = true;

      await _copyDirectory(proofsDir, safetyProofsDir);

      safetyProofsCreated = true;

      // =====================================================
      // 6. TUTUP DATABASE AKTIF
      // =====================================================

      await AppDatabase.instance.close();

      // Setelah database ditutup, hapus file pendamping lama.
      await _deleteDatabaseSidecars(databasePath);

      // =====================================================
      // 7. GANTI DATABASE
      // =====================================================

      databaseReplacementStarted = true;

      if (await activeDatabaseFile.exists()) {
        await activeDatabaseFile.delete();
      }

      await stagedDatabaseFile.copy(databasePath);

      // =====================================================
      // 8. GANTI MEDIA PRODUK
      // =====================================================

      productsReplacementStarted = true;

      if (await productsDir.exists()) {
        await productsDir.delete(recursive: true);
      }

      await _copyDirectory(stagedProductsDir, productsDir);

      // =====================================================
      // 9. GANTI BUKTI PEMBAYARAN
      // =====================================================

      proofsReplacementStarted = true;

      if (await proofsDir.exists()) {
        await proofsDir.delete(recursive: true);
      }

      await _copyDirectory(stagedProofsDir, proofsDir);

      // =====================================================
      // 10. VERIFIKASI DATABASE HASIL RESTORE
      // =====================================================

      final restoredDb = await AppDatabase.instance.database;

      final restoredIntegrity = await restoredDb.rawQuery(
        'PRAGMA integrity_check',
      );

      if (restoredIntegrity.isEmpty ||
          restoredIntegrity.first.values.first != 'ok') {
        throw Exception('Database hasil restore tidak valid.');
      }

      await _validateRequiredTables(restoredDb);

      final restoredForeignKeys = await restoredDb.rawQuery(
        'PRAGMA foreign_key_check',
      );

      if (restoredForeignKeys.isNotEmpty) {
        throw Exception(
          'Database hasil restore memiliki relasi yang tidak valid.',
        );
      }

      // Backup pengaman sengaja dipertahankan.
    } catch (e) {
      // =====================================================
      // 11. ROLLBACK
      // =====================================================

      try {
        await AppDatabase.instance.close();

        if (databaseReplacementStarted && safetyDatabaseCreated) {
          await _deleteDatabaseSidecars(databasePath);

          if (await activeDatabaseFile.exists()) {
            await activeDatabaseFile.delete();
          }

          await File(safetyDatabasePath).copy(databasePath);
        }

        if (productsReplacementStarted && safetyProductsCreated) {
          if (await productsDir.exists()) {
            await productsDir.delete(recursive: true);
          }

          await _copyDirectory(safetyProductsDir, productsDir);
        }

        if (proofsReplacementStarted && safetyProofsCreated) {
          if (await proofsDir.exists()) {
            await proofsDir.delete(recursive: true);
          }

          await _copyDirectory(safetyProofsDir, proofsDir);
        }

        // Buka kembali database lama.
        final restoredOldDb = await AppDatabase.instance.database;

        final oldIntegrity = await restoredOldDb.rawQuery(
          'PRAGMA integrity_check',
        );

        if (oldIntegrity.isEmpty || oldIntegrity.first.values.first != 'ok') {
          throw Exception('Database lama gagal diverifikasi setelah rollback.');
        }
      } catch (rollbackError) {
        throw Exception(
          'Restore gagal: $e. '
          'Rollback juga mengalami kegagalan: $rollbackError. '
          'Backup pengaman tersedia di: ${safetyDir.path}',
        );
      }

      throw Exception(
        'Restore gagal. Data lama berhasil dipulihkan. Detail: $e',
      );
    } finally {
      if (await stagingDir.exists()) {
        await stagingDir.delete(recursive: true);
      }
    }
  }

  /// Menghapus file pendamping SQLite setelah koneksi ditutup.
  static Future<void> _deleteDatabaseSidecars(String databasePath) async {
    final sidecarPaths = [
      '$databasePath-wal',
      '$databasePath-shm',
      '$databasePath-journal',
    ];

    for (final path in sidecarPaths) {
      final file = File(path);

      if (await file.exists()) {
        await file.delete();
      }
    }
  }

  /// Memastikan tabel utama POS tersedia.
  static Future<void> _validateRequiredTables(Database database) async {
    const requiredTables = [
      'categories',
      'produks',
      'customers',
      'profile',
      'penjualan',
      'penjualan_detail',
      'penjualan_pembayaran',
      'produksi',
      'stock_movements',
    ];

    final result = await database.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );

    final existingTables = result.map((row) => row['name'].toString()).toSet();

    for (final table in requiredTables) {
      if (!existingTables.contains(table)) {
        throw Exception('Tabel $table tidak ditemukan.');
      }
    }
  }

  /// Menyalin direktori secara rekursif.
  static Future<void> _copyDirectory(
    Directory source,
    Directory destination,
  ) async {
    if (!await source.exists()) return;

    await destination.create(recursive: true);

    await for (final entity in source.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is! File) continue;

      final relative = p.relative(entity.path, from: source.path);

      final target = File(p.join(destination.path, relative));

      await target.parent.create(recursive: true);

      await entity.copy(target.path);
    }
  }
}
