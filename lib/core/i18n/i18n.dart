import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;

import 'strings_en.dart';

/// Langues de l'app. Le français est la langue d'écriture du code : chaque texte affiché passe
/// par [tr], qui renvoie sa traduction anglaise quand l'app est en anglais.
enum AppLang { fr, en }

class I18n {
  I18n._();

  /// Langue en cours, fixée au démarrage (téléphone ou choix des Réglages).
  static AppLang lang = AppLang.fr;

  static bool get isEn => lang == AppLang.en;
  static String get code => lang.name;

  /// Choix des Réglages : « auto » (langue du téléphone ou du navigateur), « fr » ou « en ».
  /// En automatique : français si le téléphone est en français, anglais dans tous les autres cas.
  static AppLang resolve(String? choice) => switch (choice) {
        'fr' => AppLang.fr,
        'en' => AppLang.en,
        _ => PlatformDispatcher.instance.locale.languageCode == 'fr' ? AppLang.fr : AppLang.en,
      };

  /// Langue lue dans les réglages enregistrés (JSON « settings »), pour les tâches de fond.
  static void applyFromSettingsJson(String? raw) {
    String? choice;
    try {
      if (raw != null) choice = (jsonDecode(raw) as Map<String, dynamic>)['language'] as String?;
    } catch (_) {}
    lang = resolve(choice);
  }
}

/// Texte affiché : [fr] tel quel en français, sa traduction en anglais (le français si elle manque).
/// Les {0}, {1}… sont remplacés par [args], dans l'ordre.
String tr(String fr, [List<Object?> args = const []]) {
  var text = I18n.lang == AppLang.en ? (stringsEn[fr] ?? fr) : fr;
  for (var i = 0; i < args.length; i++) {
    text = text.replaceAll('{$i}', '${args[i]}');
  }
  return text;
}
