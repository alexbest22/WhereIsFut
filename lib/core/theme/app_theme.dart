import 'package:material_ui/material_ui.dart';

abstract final class AppTheme {
  static final ThemeData light = ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF176B45)),
    useMaterial3: true,
    scaffoldBackgroundColor: const Color(0xFFF5F8F4),
  );
}
