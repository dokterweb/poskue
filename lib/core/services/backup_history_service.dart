import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class BackupHistoryService {
  static const String _fileName = 'backup_history.json';

  static Future<File> _getHistoryFile() async {
    final directory = await getApplicationDocumentsDirectory();

    return File(p.join(directory.path, _fileName));
  }

  /// Mengambil seluruh riwayat.
  static Future<List<Map<String, dynamic>>> getHistory() async {
    final file = await _getHistoryFile();

    if (!await file.exists()) {
      return [];
    }

    try {
      final content = await file.readAsString();

      if (content.trim().isEmpty) {
        return [];
      }

      final decoded = jsonDecode(content);

      if (decoded is! List) {
        throw const FormatException('Format riwayat tidak valid.');
      }

      return decoded
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    } catch (e) {
      throw Exception('Gagal membaca riwayat backup: $e');
    }
  }

  /// Menambahkan catatan aktivitas.
  static Future<void> addHistory({
    required String activity,
    required String fileName,
    int? fileSize,
    int? databaseVersion,
    required String status,
    String? message,
  }) async {
    final file = await _getHistoryFile();

    final history = await getHistory();

    final record = <String, dynamic>{
      'id': DateTime.now().microsecondsSinceEpoch.toString(),
      'activity': activity,
      'file_name': fileName,
      'file_size': fileSize,
      'database_version': databaseVersion,
      'status': status,
      'message': message,
      'created_at': DateTime.now().toIso8601String(),
    };

    history.insert(0, record);

    // Batasi riwayat maksimal 200 aktivitas.
    if (history.length > 200) {
      history.removeRange(200, history.length);
    }

    await file.parent.create(recursive: true);

    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(history),
      flush: true,
    );
  }

  /// Menghapus seluruh riwayat.
  static Future<void> clearHistory() async {
    final file = await _getHistoryFile();

    if (await file.exists()) {
      await file.delete();
    }
  }
}
