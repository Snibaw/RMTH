enum ApiErrorKind { network, server, rejected }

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

  @override
  String toString() => 'ApiException(${kind.name}): $userMessage${details == null ? '' : ' [$details]'}';
}

String describeError(Object error) =>
    error is ApiException ? error.userMessage : 'Une erreur inattendue est survenue.';
