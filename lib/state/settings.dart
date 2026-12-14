import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart' hide Family;

import '../core/i18n/i18n.dart';
import '../core/services/book_feedback.dart';
import '../core/theme/book_theme.dart';
import 'providers.dart';

enum ReadingFont { classic, legible }

/// Réglages du lecteur, gardés sur le téléphone.
class AppSettings {
  const AppSettings({
    this.textScale = 1.0,
    this.readingFont = ReadingFont.classic,
    this.sounds = true,
    this.haptics = true,
    this.reminderEnabled = true,
    this.reminderHour = 18,
    this.reminderMinute = 0,
    this.familyNotify = false,
    this.weeklySummary = true,
    this.language = 'auto',
  });

  /// Multiplicateur de la taille du texte, de 0,9 à 1,5, en plus du réglage du téléphone.
  final double textScale;
  final ReadingFont readingFont;
  final bool sounds;
  final bool haptics;

  /// Rappel quotidien : une notification par jour tant que le souvenir du jour n'est pas écrit.
  final bool reminderEnabled;
  final int reminderHour;
  final int reminderMinute;

  /// Prévenir quand un proche écrit une nouvelle page.
  final bool familyNotify;

  /// Résumé de la semaine des familles, le lundi.
  final bool weeklySummary;

  /// Langue de l'app : « auto » (celle du téléphone), « fr » ou « en ».
  final String language;

  /// La tâche de fond tourne si l'une des notifications serveur est demandée.
  bool get wantsBackgroundChecks => familyNotify || weeklySummary;

  AppSettings copyWith({
    double? textScale,
    ReadingFont? readingFont,
    bool? sounds,
    bool? haptics,
    bool? reminderEnabled,
    int? reminderHour,
    int? reminderMinute,
    bool? familyNotify,
    bool? weeklySummary,
    String? language,
  }) =>
      AppSettings(
        textScale: textScale ?? this.textScale,
        readingFont: readingFont ?? this.readingFont,
        sounds: sounds ?? this.sounds,
        haptics: haptics ?? this.haptics,
        reminderEnabled: reminderEnabled ?? this.reminderEnabled,
        reminderHour: reminderHour ?? this.reminderHour,
        reminderMinute: reminderMinute ?? this.reminderMinute,
        familyNotify: familyNotify ?? this.familyNotify,
        weeklySummary: weeklySummary ?? this.weeklySummary,
        language: language ?? this.language,
      );

  Map<String, Object> toJson() => {
        'textScale': textScale,
        'readingFont': readingFont.name,
        'sounds': sounds,
        'haptics': haptics,
        'reminderEnabled': reminderEnabled,
        'reminderHour': reminderHour,
        'reminderMinute': reminderMinute,
        'familyNotify': familyNotify,
        'weeklySummary': weeklySummary,
        'language': language,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    T pick<T extends Enum>(List<T> values, Object? name, T fallback) =>
        values.where((v) => v.name == name).firstOrNull ?? fallback;
    const d = AppSettings();
    return AppSettings(
      textScale: (json['textScale'] as num?)?.toDouble().clamp(0.9, 1.5) ?? d.textScale,
      readingFont: pick(ReadingFont.values, json['readingFont'], d.readingFont),
      sounds: json['sounds'] as bool? ?? d.sounds,
      haptics: json['haptics'] as bool? ?? d.haptics,
      // L'ancienne « relance du soir » devient le rappel quotidien.
      reminderEnabled: (json['reminderEnabled'] as bool? ?? d.reminderEnabled) || (json['eveningNudge'] as bool? ?? false),
      reminderHour: (json['reminderHour'] as num?)?.toInt() ?? d.reminderHour,
      reminderMinute: (json['reminderMinute'] as num?)?.toInt() ?? d.reminderMinute,
      familyNotify: json['familyNotify'] as bool? ?? d.familyNotify,
      weeklySummary: json['weeklySummary'] as bool? ?? d.weeklySummary,
      language: switch (json['language']) { 'fr' => 'fr', 'en' => 'en', _ => 'auto' },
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
    BookMotion.level = 0; // animations toujours complètes (plus de réglage)
    BookFeedback.sounds = s.sounds;
    if (s.sounds) BookFeedback.preload();
    BookFeedback.haptics = s.haptics;
    I18n.lang = I18n.resolve(s.language);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);
