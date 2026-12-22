part of '../rmth_api.dart';

/// Configuration à distance, plantages et messages envoyés depuis l'app.
mixin _AdminApi on _ApiCore {
  // ---------------------------------------------------------------------------
  // Configuration à distance
  // ---------------------------------------------------------------------------

  Future<AppConfig> getConfig() => _read(
        'config',
        () => _db.from('app_config').select('key, value'),
        (json) => AppConfig.fromRows(asJsonList(json)),
      );

  /// Plantage remonté par l'app (jamais le contenu des pages). Ne lève jamais d'erreur.
  /// Certaines erreurs de la base recopient la ligne entière (« Failing row contains (…) »),
  /// donc le texte d'une page : on ne garde que le type d'erreur, jamais le contenu.
  static String _withoutUserText(String error) => error
      .replaceAll(RegExp(r'Failing row contains .*'), 'Failing row contains (…)')
      .replaceAllMapped(RegExp(r'(details|hint): .*?(?=, (?:code|hint|details):|\)$|$)', multiLine: true),
          (m) => '${m[1]}: …')
      .replaceAll(RegExp(r'Key \(.*?\)=\(.*?\)'), 'Key (…)=(…)')
      .replaceAll(RegExp(r'"[^"]{40,}"'), '"…"');

  /// [error] : seulement le type de l'erreur et la première ligne, nettoyée (voir main.dart).
  Future<void> sendCrash(String error, String stack, {required String appVersion, required String device}) async {
    if (!isSignedIn) return;
    String cut(String v, int n) => v.length > n ? v.substring(0, n) : v;
    try {
      await _db.from('crash_reports').insert({
        'error': cut(_withoutUserText(error), 2000),
        'stack': cut(stack, 8000),
        'app_version': cut(appVersion, 40),
        'device': cut(device, 200),
      });
    } catch (e) {
      AppLog.info('Plantage non envoyé : $e');
    }
  }

  // ---------------------------------------------------------------------------
  // « Une idée, un souci ? » (lu sur le tableau de bord, https://dash.snibaw.pages.dev)
  // ---------------------------------------------------------------------------

  Future<void> sendFeedback(String message, {String title = '', required String appVersion, required String device}) =>
      _guard(() => _db.from('feedback').insert({
            'title': title.trim().length > 150 ? title.trim().substring(0, 150) : title.trim(),
            'message': message.trim(),
            'app_version': appVersion,
            'device': device,
          }));
}
