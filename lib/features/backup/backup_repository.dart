import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/database/app_database.dart';
import '../../core/services/backup_service.dart';
import '../../core/services/backup_history_service.dart';

class BackupRepository {
  /// Membuat backup dan mencatat aktivitas.
  Future<File> createBackup() async {
    File? backupFile;

    try {
      final database = await AppDatabase.instance.database;

      backupFile = await BackupService.createBackup(database);

      final fileSize = await backupFile.length();

      await BackupHistoryService.addHistory(
        activity: 'backup',
        fileName: backupFile.uri.pathSegments.last,
        fileSize: fileSize,
        databaseVersion: BackupService.databaseVersion,
        status: 'success',
        message: 'Backup berhasil dibuat.',
      );

      return backupFile;
    } catch (e) {
      await BackupHistoryService.addHistory(
        activity: 'backup',
        fileName: backupFile?.uri.pathSegments.last ?? '-',
        fileSize: backupFile != null && await backupFile.exists()
            ? await backupFile.length()
            : null,
        databaseVersion: BackupService.databaseVersion,
        status: 'failed',
        message: e.toString(),
      );

      throw Exception('Gagal membuat backup: $e');
    }
  }

  /// Membagikan file backup.
  Future<void> shareBackup(File backupFile) async {
    if (!await backupFile.exists()) {
      throw Exception('File backup tidak ditemukan.');
    }

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(backupFile.path, mimeType: 'application/zip')],
        subject: 'Backup Data POS Kue',
        text: 'File backup data aplikasi POS Kue.',
      ),
    );
  }

  /// Memilih file ZIP.
  Future<File?> selectBackupFile() async {
    final result = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );

    if (result == null) return null;

    final path = result.path;

    if (path == null || path.isEmpty) {
      throw Exception('Lokasi file backup tidak dapat dibaca.');
    }

    return File(path);
  }

  /// Memvalidasi backup.
  Future<Map<String, dynamic>> validateBackup(File file) {
    return BackupService.validateBackup(file);
  }

  /// Menjalankan restore dan mencatat aktivitas.
  Future<void> restoreBackup(File file) async {
    Map<String, dynamic>? manifest;

    try {
      manifest = await BackupService.validateBackup(file);

      await BackupService.restoreBackup(file);

      await BackupHistoryService.addHistory(
        activity: 'restore',
        fileName: file.uri.pathSegments.last,
        fileSize: await file.length(),
        databaseVersion: manifest['database_version'] as int?,
        status: 'success',
        message: 'Restore berhasil dilakukan.',
      );
    } catch (e) {
      await BackupHistoryService.addHistory(
        activity: 'restore',
        fileName: file.uri.pathSegments.last,
        fileSize: await file.exists() ? await file.length() : null,
        databaseVersion: manifest?['database_version'] as int?,
        status: 'failed',
        message: e.toString(),
      );

      throw Exception('Gagal melakukan restore: $e');
    }
  }

  /// Mengambil riwayat aktivitas.
  Future<List<Map<String, dynamic>>> getHistory() {
    return BackupHistoryService.getHistory();
  }

  /// Menghapus riwayat aktivitas.
  Future<void> clearHistory() {
    return BackupHistoryService.clearHistory();
  }
}
