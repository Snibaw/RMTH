part of 'models.dart';

/// Identifiant OAuth Google « Application Web » (public) : la connexion marche avant même de lire la configuration.
const defaultGoogleWebClientId = '594243369625-0srvj33327sg2v0qu1omtup4b5ates64.apps.googleusercontent.com';

/// Configuration lue au démarrage (table `app_config`).
class AppConfig {
  const AppConfig({
    this.message,
    this.messageLevel = 'info',
    this.minVersion = '0.0.0',
    this.googleWebClientId = defaultGoogleWebClientId,
    this.features = const {},
    this.catalogVersion = '',
    this.sounds = const {},
  });

  factory AppConfig.fromRows(List<Json> rows) {
    final map = {for (final r in rows) asString(r['key']): r['value']};
    final message = map['message'];
    final features = map['features'];
    return AppConfig(
      message: message is Map ? asString(message['text']) : (message is String ? message : null),
      messageLevel: message is Map ? asString(message['level'], 'info') : 'info',
      minVersion: asString(map['min_version'], '0.0.0'),
      googleWebClientId: asString(map['google_web_client_id'], defaultGoogleWebClientId),
      features: features is Map ? {for (final e in features.entries) e.key.toString(): e.value == true} : const {},
      catalogVersion: asString(map['catalog_version']),
      sounds: map['sounds'] is Map ? Map<String, dynamic>.from(map['sounds'] as Map) : const {},
    );
  }

  final String? message;
  final String messageLevel;
  final String minVersion;
  final String googleWebClientId;
  final Map<String, bool> features;
  final String catalogVersion;

  /// Sons choisis par l'administrateur (banc d'essai) : {"page": ["page/a.wav"], "papy_mode": "babble"}.
  final Map<String, dynamic> sounds;

  bool feature(String name) => features[name] ?? false;
}
