import 'dart:io';

import '../backup/backup_repository.dart';
import '../../core/services/reset_data_service.dart';

class ResetDataRepository {
  final BackupRepository _backupRepository = BackupRepository();

  /// Backup wajib berhasil sebelum reset dijalankan.
  ///
  /// Mengembalikan file backup agar UI dapat menampilkan
  /// informasi backup yang berhasil dibuat.
  Future<File> resetAllData() async {
    // 1. Buat backup otomatis terlebih dahulu.
    // Jika gagal, exception akan menghentikan proses.
    final backupFile = await _backupRepository.createBackup();

    // 2. Pastikan file backup benar-benar tersedia.
    if (!await backupFile.exists()) {
      throw Exception('Backup tidak ditemukan. Reset data dibatalkan.');
    }

    if (await backupFile.length() <= 0) {
      throw Exception('File backup kosong. Reset data dibatalkan.');
    }

    // 3. Jalankan reset setelah backup berhasil.
    await ResetDataService.resetAllData();

    return backupFile;
  }
}
