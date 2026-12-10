import 'package:flutter/foundation.dart' show ValueNotifier;

enum ApiErrorKind { network, server, rejected, cancelled }

class ApiException implements Exception {
  const ApiException._(this.kind, this.userMessage, [this.details]);

  const ApiException.network()
      : this._(
          ApiErrorKind.network,
          'Impossible de joindre la bibliothèque familiale. Vérifie ta connexion internet puis réessaie.',
        );

  const ApiException.server([String? details])
      : this._(
          ApiErrorKind.server,
          'Le serveur a rencontré un problème. Réessaie dans un instant.',
          details,
        );

  /// Le lecteur a fermé la fenêtre (Google…) : rien à afficher.
  const ApiException.cancelled() : this._(ApiErrorKind.cancelled, '');

  factory ApiException.rejected({String? userMessage, String? details}) {
    final message = (userMessage == null || userMessage.trim().isEmpty)
        ? "L'action n'a pas pu aboutir."
        : userMessage.trim();
    return ApiException._(ApiErrorKind.rejected, message, details);
  }

  final ApiErrorKind kind;
  final String userMessage;
  final String? details;

  bool get isNetwork => kind == ApiErrorKind.network;
  bool get isCancelled => kind == ApiErrorKind.cancelled;

  @override
  String toString() => 'ApiException(${kind.name}): $userMessage${details == null ? '' : ' [$details]'}';
}

String describeError(Object error) =>
    error is ApiException ? error.userMessage : 'Une erreur inattendue est survenue.';

/// Message renvoyé par le serveur à un compte banni (voir la migration « semaine_propositions_bannis »).
const bannedMarker = 'COMPTE_BANNI';

/// Passe à vrai dès qu'une requête est refusée parce que le compte est banni.
final accountBanned = ValueNotifier<bool>(false);

/// Message renvoyé par le serveur quand un compte démo tente un échange (famille, post-it…).
const demoMarker = 'COMPTE_DEMO';

const demoMessage =
    'En mode démo, ton livre reste privé. Crée ton compte (Réglages › Compte) pour le garder et partager avec ta famille.';
