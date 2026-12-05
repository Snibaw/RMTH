import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart' hide Family;

import '../core/services/book_feedback.dart';
import '../core/theme/book_theme.dart';
import 'providers.dart';

enum ReadingFont { classic, legible }

enum AnimationLevel { full, reduced, none }

/// Ambiance de la page : papier clair, sépia, « à la bougie », ou selon l'heure de la journée.
enum PaperTheme { light, sepia, candle, auto }

/// Réglages du lecteur, gardés sur le téléphone.
class AppSettings {
  const AppSettings({
    this.textScale = 1.0,
    this.readingFont = ReadingFont.classic,
    this.paperTheme = PaperTheme.light,
    this.animations = AnimationLevel.full,
    this.sounds = false,
    this.haptics = true,
    this.reminderEnabled = false,
    this.reminderHour = 18,
    this.reminderMinute = 0,
    this.reminderDays = const {1, 2, 3, 4, 5, 6, 7},
    this.eveningNudge = false,
    this.dailyChapters = const {},
    this.ambientDust = true,
    this.seasonal = true,
    this.coverOnLaunch = true,
  });

  /// Multiplicateur de la taille du texte, de 0,9 à 1,5, en plus du réglage du téléphone.
  final double textScale;
  final ReadingFont readingFont;
  final PaperTheme paperTheme;
  final AnimationLevel animations;
  final bool sounds;
  final bool haptics;
  final bool reminderEnabled;
  final int reminderHour;
  final int reminderMinute;

  /// Jours du rappel, 1 = lundi … 7 = dimanche.
  final Set<int> reminderDays;
  final bool eveningNudge;

  /// Chapitres d'où vient le souvenir du jour ; vide = « surprends-moi ».
  final Set<int> dailyChapters;
  final bool ambientDust;
  final bool seasonal;
  final bool coverOnLaunch;

  AppSettings copyWith({
    double? textScale,
    ReadingFont? readingFont,
    PaperTheme? paperTheme,
    AnimationLevel? animations,
    bool? sounds,
    bool? haptics,
    bool? reminderEnabled,
    int? reminderHour,
    int? reminderMinute,
    Set<int>? reminderDays,
    bool? eveningNudge,
    Set<int>? dailyChapters,
    bool? ambientDust,
    bool? seasonal,
    bool? coverOnLaunch,
  }) =>
      AppSettings(
        textScale: textScale ?? this.textScale,
        readingFont: readingFont ?? this.readingFont,
        paperTheme: paperTheme ?? this.paperTheme,
        animations: animations ?? this.animations,
        sounds: sounds ?? this.sounds,
        haptics: haptics ?? this.haptics,
        reminderEnabled: reminderEnabled ?? this.reminderEnabled,
        reminderHour: reminderHour ?? this.reminderHour,
        reminderMinute: reminderMinute ?? this.reminderMinute,
        reminderDays: reminderDays ?? this.reminderDays,
        eveningNudge: eveningNudge ?? this.eveningNudge,
        dailyChapters: dailyChapters ?? this.dailyChapters,
        ambientDust: ambientDust ?? this.ambientDust,
        seasonal: seasonal ?? this.seasonal,
        coverOnLaunch: coverOnLaunch ?? this.coverOnLaunch,
      );

  Map<String, Object> toJson() => {
        'textScale': textScale,
        'readingFont': readingFont.name,
        'paperTheme': paperTheme.name,
        'animations': animations.name,
        'sounds': sounds,
        'haptics': haptics,
        'reminderEnabled': reminderEnabled,
        'reminderHour': reminderHour,
        'reminderMinute': reminderMinute,
        'reminderDays': reminderDays.toList(),
        'eveningNudge': eveningNudge,
        'dailyChapters': dailyChapters.toList(),
        'ambientDust': ambientDust,
        'seasonal': seasonal,
        'coverOnLaunch': coverOnLaunch,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    T pick<T extends Enum>(List<T> values, Object? name, T fallback) =>
        values.where((v) => v.name == name).firstOrNull ?? fallback;
    Set<int> ints(Object? value, Set<int> fallback) =>
        value is List ? value.whereType<num>().map((e) => e.toInt()).toSet() : fallback;
    const d = AppSettings();
    return AppSettings(
      textScale: (json['textScale'] as num?)?.toDouble().clamp(0.9, 1.5) ?? d.textScale,
      readingFont: pick(ReadingFont.values, json['readingFont'], d.readingFont),
      paperTheme: pick(PaperTheme.values, json['paperTheme'], d.paperTheme),
      animations: pick(AnimationLevel.values, json['animations'], d.animations),
      sounds: json['sounds'] as bool? ?? d.sounds,
      haptics: json['haptics'] as bool? ?? d.haptics,
      reminderEnabled: json['reminderEnabled'] as bool? ?? d.reminderEnabled,
      reminderHour: (json['reminderHour'] as num?)?.toInt() ?? d.reminderHour,
      reminderMinute: (json['reminderMinute'] as num?)?.toInt() ?? d.reminderMinute,
      reminderDays: ints(json['reminderDays'], d.reminderDays),
      eveningNudge: json['eveningNudge'] as bool? ?? d.eveningNudge,
      dailyChapters: ints(json['dailyChapters'], d.dailyChapters),
      ambientDust: json['ambientDust'] as bool? ?? d.ambientDust,
      seasonal: json['seasonal'] as bool? ?? d.seasonal,
      coverOnLaunch: json['coverOnLaunch'] as bool? ?? d.coverOnLaunch,
    );
  }
}

class SettingsNotifier extends Notifier<AppSettings> {
  static const _key = 'settings';

  @override
  AppSettings build() {
    final raw = ref.watch(sharedPrefsProvider).getString(_key);
    AppSettings settings;
    try {
      settings = raw == null ? const AppSettings() : AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      settings = const AppSettings();
    }
    _apply(settings);
    return settings;
  }

  void update(AppSettings Function(AppSettings s) change) {
    final next = change(state);
    _apply(next);
    state = next;
    ref.read(sharedPrefsProvider).setString(_key, jsonEncode(next.toJson()));
  }

  /// Les styles de texte et les transitions lisent ces valeurs statiques.
  static void _apply(AppSettings s) {
    BookText.legible = s.readingFont == ReadingFont.legible;
    BookMotion.level = s.animations.index;
    BookFeedback.sounds = s.sounds;
    BookFeedback.haptics = s.haptics;
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);
