import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

abstract final class BookColors {
  static const paper = Color(0xFFF4ECDD);
  static const paperLight = Color(0xFFFAF5EA);
  static const paperShade = Color(0xFFE8DAC0);
  static const paperEdge = Color(0xFFD5C2A0);
  static const line = Color(0xFFDCCDB2);

  static const ink = Color(0xFF2F2521);
  static const inkSoft = Color(0xFF6B5A4D);
  static const inkFaint = Color(0xFFA28F7B);

  static const gold = Color(0xFFAE8A52);
  static const goldLight = Color(0xFFD9BE86);
  static const seal = Color(0xFF8E3B2E);
  static const leather = Color(0xFF4E3123);
  static const leatherDark = Color(0xFF34201A);

  static const terracotta = Color(0xFFB4694B);
  static const sage = Color(0xFF7A9070);
  static const rose = Color(0xFFAE6F7B);
  static const slate = Color(0xFF64809C);
  static const plum = Color(0xFF85698F);
  static const ochre = Color(0xFFC0954A);

  static const chapterPalette = [terracotta, rose, slate, sage, ochre, plum];
  static const peoplePalette = [
    Color(0xFFA9785A),
    Color(0xFF7E9470),
    Color(0xFFB4806A),
    Color(0xFFAC6F7F),
    Color(0xFF6F8BA5),
    Color(0xFF8E7A9E),
    Color(0xFF9C8A5E),
  ];
  static const spinePalette = [
    Color(0xFF6E2F2A),
    Color(0xFF2F4A3E),
    Color(0xFF2E3F5C),
    Color(0xFF5A3D5C),
    Color(0xFF7A5230),
    Color(0xFF3F3A33),
  ];

  static Color chapter(int index) => chapterPalette[index.abs() % chapterPalette.length];
  static Color person(int id) => peoplePalette[id.abs() % peoplePalette.length];
  static Color spine(int id) => spinePalette[id.abs() % spinePalette.length];
}

abstract final class BookText {
  static TextStyle display({double size = 32, Color color = BookColors.ink, bool italic = true}) =>
      GoogleFonts.cormorantGaramond(
        fontSize: size,
        fontWeight: FontWeight.w700,
        fontStyle: italic ? FontStyle.italic : FontStyle.normal,
        color: color,
        height: 1.1,
      );

  static TextStyle heading({double size = 23, Color color = BookColors.ink}) =>
      GoogleFonts.cormorantGaramond(fontSize: size, fontWeight: FontWeight.w700, color: color, height: 1.15);

  static TextStyle question({double size = 21, Color color = BookColors.ink}) =>
      GoogleFonts.cormorantGaramond(fontSize: size, fontWeight: FontWeight.w600, color: color, height: 1.2);

  static TextStyle body({double size = 16.5, Color color = BookColors.ink}) =>
      GoogleFonts.ebGaramond(fontSize: size, color: color, height: 1.5);

  static TextStyle prose({double size = 16.5, Color color = BookColors.ink}) =>
      GoogleFonts.ebGaramond(fontSize: size, color: color, height: 1.55, fontStyle: FontStyle.italic);

  static TextStyle caption({double size = 13.5, Color color = BookColors.inkSoft}) =>
      GoogleFonts.ebGaramond(fontSize: size, color: color, fontStyle: FontStyle.italic, height: 1.35);

  static TextStyle label({double size = 11.5, Color color = BookColors.gold}) =>
      GoogleFonts.ebGaramond(fontSize: size, color: color, fontWeight: FontWeight.w600, letterSpacing: 2.2);

  static TextStyle number({double size = 44, Color color = BookColors.terracotta}) =>
      GoogleFonts.cormorantGaramond(fontSize: size, fontWeight: FontWeight.w600, color: color, height: 1);

  static TextStyle dropCap({Color color = BookColors.seal}) =>
      GoogleFonts.cormorantGaramond(fontWeight: FontWeight.w700, color: color, height: 1);
}

abstract final class BookTheme {
  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: BookColors.terracotta,
      brightness: Brightness.light,
    ).copyWith(
      primary: BookColors.leather,
      onPrimary: BookColors.paperLight,
      secondary: BookColors.terracotta,
      surface: BookColors.paper,
      onSurface: BookColors.ink,
      error: BookColors.seal,
    );

    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    return base.copyWith(
      scaffoldBackgroundColor: BookColors.paper,
      textTheme: GoogleFonts.ebGaramondTextTheme(base.textTheme).apply(
        bodyColor: BookColors.ink,
        displayColor: BookColors.ink,
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: BookColors.terracotta,
        selectionColor: Color(0x40B4694B),
        selectionHandleColor: BookColors.terracotta,
      ),
      dividerColor: BookColors.line,
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: BookColors.terracotta),
      inputDecorationTheme: InputDecorationTheme(
        hintStyle: BookText.caption(size: 16, color: BookColors.inkFaint),
        labelStyle: BookText.caption(size: 15),
        floatingLabelStyle: BookText.caption(size: 15, color: BookColors.terracotta),
        enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: BookColors.paperEdge)),
        focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: BookColors.terracotta, width: 1.4)),
        errorBorder: const UnderlineInputBorder(borderSide: BorderSide(color: BookColors.seal)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: BookColors.leather,
          foregroundColor: BookColors.paperLight,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          textStyle: BookText.body(size: 16).copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.4),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: BookColors.inkSoft,
          textStyle: BookText.body(size: 15.5).copyWith(fontStyle: FontStyle.italic),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: BookColors.leather,
          side: const BorderSide(color: BookColors.gold),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          textStyle: BookText.body(size: 15.5).copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: BookColors.paperLight,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: BookColors.goldLight),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: BookColors.paperLight,
        contentTextStyle: BookText.body(size: 15),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: const BorderSide(color: BookColors.goldLight),
        ),
      ),
    );
  }
}
