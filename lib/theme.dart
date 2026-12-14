import 'package:flutter/material.dart';

/// Style « Vitalité » repris de TéléMed.
class Couleurs {
  static const vert = Color(0xFF047857);
  static const vertFonce = Color(0xFF065F46);
  static const vertPale = Color(0xFFECFDF5);
  static const fond = Color(0xFFF4FAF7);
  static const texte = Color(0xFF0F172A);
  static const texteDoux = Color(0xFF475569);
  static const alerte = Color(0xFFB91C1C);
  static const alertePale = Color(0xFFFEE2E2);
  static const orange = Color(0xFF9A3412);
  static const orangePale = Color(0xFFFFEDD5);
}

ThemeData themeTeleSuivi() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: Couleurs.vert, primary: Couleurs.vert),
    scaffoldBackgroundColor: Couleurs.fond,
  );
  return base.copyWith(
    appBarTheme: const AppBarTheme(
      backgroundColor: Couleurs.fond,
      foregroundColor: Couleurs.texte,
      elevation: 0,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(fontSize: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}
