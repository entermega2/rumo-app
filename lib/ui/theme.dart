import 'package:flutter/material.dart';

const rumoYellow = Color(0xFFFFD60A);
const rumoBg = Color(0xFF0B0B0C);
const rumoCard = Color(0xFF1C1C1F);
const rumoRed = Color(0xFFE5484D);
const rumoGreen = Color(0xFF46C46E);

/// Alto contraste e letra grande: pensado para baixa visão e leitor de ecrã.
ThemeData rumoTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: const ColorScheme.dark(
      primary: rumoYellow,
      onPrimary: Colors.black,
      secondary: rumoYellow,
      surface: rumoBg,
      onSurface: Colors.white,
      error: rumoRed,
    ),
    scaffoldBackgroundColor: rumoBg,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(fontSizeFactor: 1.15, bodyColor: Colors.white, displayColor: Colors.white),
    appBarTheme: const AppBarTheme(
      backgroundColor: rumoBg,
      foregroundColor: Colors.white,
      centerTitle: false,
      titleTextStyle: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: Colors.white),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: rumoYellow,
        foregroundColor: Colors.black,
        minimumSize: const Size.fromHeight(64),
        textStyle: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(60),
        side: const BorderSide(color: Colors.white54, width: 2),
        textStyle: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      labelStyle: TextStyle(fontSize: 18),
    ),
    sliderTheme: const SliderThemeData(trackHeight: 6),
  );
}
