/// Réglages chiffrés de l'app, réunis ici pour ne pas les chercher dans tout le code.
/// Côté serveur, la place par livre est dans `app_config.media_quota_mb` (100 Mo).
abstract final class Limits {
  /// Une seule photo par page (choix de Snibaw, 8 décembre).
  static const photosPerPage = 1;

  /// Photos de page : plus grand côté et qualité JPEG à l'envoi.
  static const photoMaxSide = 1600.0;
  static const photoQuality = 80;

  /// Photo de profil.
  static const avatarMaxSide = 512.0;
  static const avatarQuality = 82;

  /// Adresse temporaire d'un fichier privé : valable une heure, renouvelée au bout de 50 minutes.
  static const signedUrlSeconds = 3600;
  static const signedUrlReuse = Duration(minutes: 50);

  /// Pages écrites sans réseau : nouvel essai d'envoi.
  static const outboxRetry = Duration(seconds: 45);

  /// Lecture par tranches (le serveur ne renvoie pas plus de 1 000 lignes d'un coup).
  static const pageSize = 1000;
}
