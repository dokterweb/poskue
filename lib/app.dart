import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';
import 'features/sales/sales_screen.dart';

class PosKueApp extends StatelessWidget {
  const PosKueApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'POS Kue',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const SalesScreen(),
    );
  }
}
