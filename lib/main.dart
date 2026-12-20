import 'package:flutter/material.dart';

import 'app.dart';
import 'core/database/app_database.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Inisialisasi database SQLite.
  await AppDatabase.instance.database;

  runApp(const PosKueApp());
}
