part of '../rmth_api.dart';

/// Compte Google, profil du lecteur, export et suppression du compte.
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
  Future<void> signInWithGoogle(String webClientId) async {
    final token = await _googleIdToken(webClientId);
    await dropGuestSession();
    await _guard(() => _auth.signInWithIdToken(provider: OAuthProvider.google, idToken: token));
    await clearCache();
  }

  /// Déconnexion : le livre reste sur le serveur, on le retrouve en se reconnectant avec Google.
  Future<void> signOut() async {
    try {
      await _auth.signOut(scope: SignOutScope.local);
    } catch (_) {}
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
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

  /// Toutes mes données, en JSON (« Télécharger mes données »).
  Future<String> exportMyData() async {
    final id = myId;
    final data = await _guard(() async => {
          'exporte_le': DateTime.now().toIso8601String(),
          'profil': await _db.from('profiles').select().eq('id', id).single(),
          'pages': await _db.from('answers').select().eq('user_id', id),
          'brouillons': await _db.from('drafts').select(),
          'questions_posees': await _db.from('custom_questions').select().or('asker_id.eq.$id,target_id.eq.$id'),
          'petits_mots': await _db.from('comments').select().eq('user_id', id),
          'reactions': await _db.from('reactions').select().eq('user_id', id),
          'fichiers': await _db.from('media').select().eq('user_id', id),
          'familles': await _db.from('family_members').select('role, joined_at, families(name)').eq('user_id', id),
          'parentes': await _db.from('relations').select().eq('user_id', id),
        });
    return const JsonEncoder.withIndent('  ').convert(data);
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
