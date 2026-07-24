import 'package:flutter/material.dart';

ThemeData buildAppTheme() {
  // 鸿狐以火红为意象；用 ColorScheme.fromSeed 派生一份即可。
  const seed = Color(0xFFD63A1E);
  final scheme = ColorScheme.fromSeed(seedColor: seed);
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      centerTitle: false,
    ),
  );
}
