part of '../rmth_api.dart';

/// Compte Google, profil du lecteur et suppression du compte.
mixin _AccountApi on _ApiCore {
  // ---------------------------------------------------------------------------
  // Compte
  // ---------------------------------------------------------------------------

  /// Ferme une ancienne session invitée (anonyme) restée sur le téléphone : seule Google ouvre un livre.
  Future<void> dropGuestSession() async {
    if (_auth.currentUser?.isAnonymous ?? false) {
      try {
        await _auth.signOut(scope: SignOutScope.local);
      } catch (_) {}
    }
  }

  /// Prénom et nom fournis par Google, pour pré-remplir le profil d'un nouveau livre.
  (String, String) get googleName {
    final meta = _auth.currentUser?.userMetadata ?? const {};
    String read(String key) => (meta[key] ?? '').toString().trim();
    final given = read('given_name');
    final family = read('family_name');
    if (given.isNotEmpty) return (given, family);
    final full = read('full_name').isNotEmpty ? read('full_name') : read('name');
    if (full.isEmpty) return ('', '');
    final space = full.indexOf(' ');
    return space < 0 ? (full, '') : (full.substring(0, space), full.substring(space + 1).trim());
  }

  static bool _googleReady = false;

  /// Ouvre la fenêtre Google et renvoie le jeton d'identité.
  Future<String> _googleIdToken(String webClientId) async {
    if (webClientId.isEmpty) {
      throw ApiException.rejected(
        userMessage: 'La connexion Google n\'est pas encore configurée. Réessaie après la prochaine mise à jour.',
      );
    }
    final google = GoogleSignIn.instance;
    try {
      if (!_googleReady) {
        await google.initialize(serverClientId: webClientId);
        _googleReady = true;
      }
      final account = await google.authenticate();
      final token = account.authentication.idToken;
      if (token == null) throw ApiException.rejected(userMessage: 'Google n\'a pas renvoyé d\'identité.');
      return token;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) throw const ApiException.cancelled();
      throw ApiException.rejected(
          userMessage: 'La connexion Google n\'a pas abouti.', details: '${e.code} ${e.description}');
    }
  }

  /// Connexion Google : retrouve le livre relié à ce compte, ou en ouvre un neuf.
  Future<void> signInWithGoogle(String webClientId) => signInWithGoogleToken(webClientId, null);

  /// Même chose avec un jeton déjà obtenu (site web : bouton officiel de Google).
  Future<void> signInWithGoogleToken(String webClientId, String? idToken) async {
    final token = idToken ?? await _googleIdToken(webClientId);
    await dropGuestSession();
    await _guard(() => _auth.signInWithIdToken(provider: OAuthProvider.google, idToken: token));
    await clearCache();
    unawaited(Push.register());
  }

  /// Déconnexion : le livre reste sur le serveur, on le retrouve en se reconnectant avec Google.
  /// [everywhere] : ferme aussi le compte sur tous les autres téléphones (téléphone perdu ou volé).
  /// Il faut être en ligne : en cas d'échec, l'erreur remonte et rien n'est fermé.
  Future<void> signOut({bool everywhere = false}) async {
    // D'abord les autres téléphones (ce téléphone reste ouvert si le serveur ne répond pas),
    // puis celui-ci.
    if (everywhere) await _guard(() => _auth.signOut(scope: SignOutScope.others));
    // Site web : ni notifications ni GoogleSignIn (le bouton Google du site s'en passe), et
    // les attendre pouvait bloquer la déconnexion.
    if (!kIsWeb) await Push.unregister();
    try {
      await _auth.signOut(scope: SignOutScope.local);
    } catch (_) {}
    if (!kIsWeb) {
      try {
        await GoogleSignIn.instance.signOut().timeout(const Duration(seconds: 5));
      } catch (_) {}
    }
    await clearCache();
  }

  /// Supprime le compte et tout ce qu'il contient, puis repart sur un livre neuf.
  Future<void> deleteMyAccount() async {
    final id = myId;
    try {
      final files = await _db.storage.from(RmthApi.mediaBucket).list(path: id);
      if (files.isNotEmpty)
        await _db.storage.from(RmthApi.mediaBucket).remove([for (final f in files) '$id/${f.name}']);
    } catch (e) {
      AppLog.warn('Fichiers non effacés', e);
    }
    await _guard(() => _db.rpc('delete_my_account'));
    try {
      await _auth.signOut();
    } catch (_) {}
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    await clearCache();
  }

  /// Note la visite (gardien, ménage des livres abandonnés).
  Future<void> touchMe() async {
    try {
      await _db.rpc('touch_me');
    } catch (e) {
      AppLog.info('touch_me : $e');
    }
  }

  // ---------------------------------------------------------------------------
  // Lecteur
  // ---------------------------------------------------------------------------

  Future<Person> getMe() {
    final id = myId;
    return _read(
      'me_$id',
      () => _db.from('profiles').select().eq('id', id).single(),
      (json) => Person.fromJson(Map<String, dynamic>.from(json as Map), email: myEmail, isAnonymous: false),
    );
  }

  Future<String?> updateMe(String firstname, String lastname) async {
    final id = myId;
    await _guard(
        () => _db.from('profiles').update({'firstname': firstname.trim(), 'lastname': lastname.trim()}).eq('id', id));
    return null;
  }

  /// Champs libres du profil : couverture, anniversaire, petit profil.
  Future<void> updateProfile(Map<String, Object?> fields) =>
      _guard(() => _db.from('profiles').update(fields).eq('id', myId));
}
