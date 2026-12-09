import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

abstract final class BookColors {
  // Papier crème et doux, comme dans la V1.
  static const paper = Color(0xFFF3EDDF);
  static const paperLight = Color(0xFFFBF7EE);
  static const paperShade = Color(0xFFEBE3CF);
  static const paperEdge = Color(0xFFDCCFB5);
  static const line = Color(0xFFE4D9C4);

  // Encre brune adoucie plutôt que noire.
  static const ink = Color(0xFF4A3D35);
  static const inkSoft = Color(0xFF67574C); // contraste ≥ 4,5:1 sur le papier
  static const inkFaint = Color(0xFF928170); // contraste ≥ 3:1 (indications, détails)

  static const gold = Color(0xFFC3936A);
  static const goldLight = Color(0xFFE6CDA8);
  static const seal = Color(0xFFD9786A);
  static const leather = Color(0xFFA97D5E);
  static const leatherDark = Color(0xFF6E5241);

  // Couleurs pastel des onglets et accents.
  static const terracotta = Color(0xFFD38E68);
  static const sage = Color(0xFF8DAE85);
  static const rose = Color(0xFFD48A9A);
  static const slate = Color(0xFF82A3C2);
  static const plum = Color(0xFFB39BD1);
  static const ochre = Color(0xFFE2B866);

  static const chapterPalette = [
    Color(0xFFF4A77E),
    Color(0xFFF28FA2),
    Color(0xFF86BDEB),
    Color(0xFF9CC08F),
    Color(0xFFE8C26A),
    Color(0xFFB7A0D8),
  ];
  static const peoplePalette = [
    Color(0xFFBF9B7F),
    Color(0xFF9FB997),
    Color(0xFFCCA27E),
    Color(0xFFCB94A3),
    Color(0xFF8DA9BB),
    Color(0xFFB5A0C4),
    Color(0xFFAB9A7F),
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
  /// Couleur stable d'un lecteur, tirée de son identifiant.
  static Color person(String id) => peoplePalette[_stableHash(id) % peoplePalette.length];

  static int _stableHash(String text) {
    var h = 0;
    for (final unit in text.codeUnits) {
      h = (h * 31 + unit) & 0x7fffffff;
    }
    return h;
  }
  static Color spine(int id) => spinePalette[id.abs() % spinePalette.length];

  /// Version plus foncée d'une couleur pastel, pour l'utiliser comme couleur de texte lisible.
  static Color deepen(Color color, [double amount = 0.38]) => Color.lerp(color, ink, amount)!;
}

/// Niveau d'animation choisi dans les réglages (0 complet, 1 réduit, 2 aucune).
/// Le réglage d'accessibilité du téléphone « supprimer les animations » compte comme « aucune ».
abstract final class BookMotion {
  static int level = 0;

  static bool get _systemOff =>
      WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;

  /// Toutes les animations, y compris les pages qui se tournent et les petits effets.
  static bool get full => level == 0 && !_systemOff;

  /// Aucune animation du tout.
  static bool get none => level == 2 || _systemOff;

  static Duration scaled(Duration d) => none ? Duration.zero : d;
}

/// Lora (serif robuste, grand œil) pour la lecture, Nunito pour les petites capitales.
/// Avec la police « lisible », Atkinson Hyperlegible remplace Lora partout, sans italique.
/// Les tailles passées sont réduites pour garder les gabarits d'origine.
abstract final class BookText {
  static const _serifScale = 0.86;

  /// Police de lecture très lisible (réglage), lue à chaque construction de style.
  static bool legible = false;

  static TextStyle _serif({
    required double fontSize,
    FontWeight? fontWeight,
    FontStyle fontStyle = FontStyle.normal,
    required Color color,
    double? height,
  }) {
    if (legible) {
      return GoogleFonts.atkinsonHyperlegible(
        fontSize: fontSize * 1.02,
        fontWeight: fontWeight == null ? FontWeight.w400 : FontWeight.w700,
        color: color,
        height: height,
      );
    }
    return GoogleFonts.lora(fontSize: fontSize, fontWeight: fontWeight, fontStyle: fontStyle, color: color, height: height);
  }

  static TextStyle display({double size = 32, Color color = BookColors.ink, bool italic = false}) => _serif(
        fontSize: size * _serifScale,
        fontWeight: FontWeight.w600,
        fontStyle: italic ? FontStyle.italic : FontStyle.normal,
        color: color,
        height: 1.2,
      );

  static TextStyle heading({double size = 23, Color color = BookColors.ink}) =>
      _serif(fontSize: size * _serifScale, fontWeight: FontWeight.w600, color: color, height: 1.25);

  static TextStyle question({double size = 21, Color color = BookColors.ink}) =>
      _serif(fontSize: size * _serifScale, fontWeight: FontWeight.w600, color: color, height: 1.3);

  static TextStyle body({double size = 16.5, Color color = BookColors.ink}) =>
      _serif(fontSize: size * 0.92, color: color, height: 1.5);

  static TextStyle prose({double size = 16.5, Color color = BookColors.ink}) =>
      _serif(fontSize: size * 0.92, color: color, height: 1.6, fontStyle: FontStyle.italic);

  static TextStyle caption({double size = 13.5, Color color = BookColors.inkSoft}) =>
      _serif(fontSize: size * 0.9, color: color, fontStyle: FontStyle.italic, height: 1.4);

  static TextStyle label({double size = 11.5, Color color = BookColors.gold}) =>
      GoogleFonts.nunito(fontSize: size, color: color, fontWeight: FontWeight.w800, letterSpacing: 1.3);

  static TextStyle number({double size = 44, Color color = BookColors.terracotta}) =>
      _serif(fontSize: size * _serifScale, fontWeight: FontWeight.w600, color: color, height: 1);

  static TextStyle dropCap({Color color = BookColors.seal}) =>
      legible ? GoogleFonts.atkinsonHyperlegible(fontWeight: FontWeight.w700, color: color, height: 1)
          : GoogleFonts.lora(fontWeight: FontWeight.w700, color: color, height: 1);

  /// Écriture manuscrite, pour les notes et post-it.
  static TextStyle hand({double size = 24, Color color = BookColors.ink}) =>
      GoogleFonts.caveat(fontSize: size, color: color, fontWeight: FontWeight.w600, height: 1.15);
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
      textTheme: (BookText.legible ? GoogleFonts.atkinsonHyperlegibleTextTheme(base.textTheme) : GoogleFonts.loraTextTheme(base.textTheme)).apply(
        bodyColor: BookColors.ink,
        displayColor: BookColors.ink,
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: BookColors.terracotta,
        selectionColor: Color(0x40D38E68),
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
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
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
        constraints: const BoxConstraints(minWidth: 280, maxWidth: 560),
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
