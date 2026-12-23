part of '../rmth_api.dart';

/// Comptes (Google, e-mail + mot de passe, mode démo), profil du lecteur et suppression du compte.
mixin _AccountApi on _ApiCore {
  // ---------------------------------------------------------------------------
  // Compte
  // ---------------------------------------------------------------------------

  /// Ferme une session démo restée ouverte avant d'ouvrir un vrai compte (écran de bienvenue).
  Future<void> dropGuestSession() async {
    if (_auth.currentUser?.isAnonymous ?? false) {
      try {
        await _auth.signOut(scope: SignOutScope.local);
      } catch (_) {}
    }
  }

  static String _clean(String email) => email.trim().toLowerCase();

  /// Vérifie l'adresse avant de l'envoyer : forme correcte et pas d'adresse jetable.
  Future<void> checkEmail(String email) async {
    final ok = await _guard(() => _db.rpc('email_allowed', params: {'p_email': _clean(email)}));
    if (ok != true) {
      throw ApiException.rejected(
          userMessage: tr('Cette adresse n\'est pas acceptée. Utilise ton adresse e-mail habituelle (pas d\'adresse jetable).'));
    }
  }

  static String get _useGoogle =>
      tr('Cette adresse est reliée à un compte Google : connecte-toi avec le bouton « Continuer avec Google ».');
  static String get _usePassword =>
      tr('Cette adresse a un compte avec mot de passe : connecte-toi avec ton e-mail et ton mot de passe.');

  /// Une adresse = un seul mode de connexion : 'google', 'email' ou null (pas de compte).
  Future<String?> _loginKind(String email) async {
    final kind = await _guard(() => _db.rpc('email_login_kind', params: {'p_email': _clean(email)}));
    return kind is String ? kind : null;
  }

  Future<void> _refuseIfGoogle(String email) async {
    if (await _loginKind(email) == 'google') throw ApiException.rejected(userMessage: _useGoogle);
  }

  /// Adresse e-mail contenue dans un jeton Google (partie centrale du JWT).
  static String? _tokenEmail(String idToken) {
    try {
      final part = idToken.split('.')[1];
      final json = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(part)))) as Map;
      return json['email'] as String?;
    } catch (_) {
      return null;
    }
  }

  Future<void> _refuseIfPassword(String idToken) async {
    final email = _tokenEmail(idToken);
    if (email != null && await _loginKind(email) == 'email') throw ApiException.rejected(userMessage: _usePassword);
  }

  /// Inscription par e-mail : un code à 6 chiffres part par mail. Renvoie faux si l'adresse a déjà un livre.
  Future<bool> signUpWithEmail(String email, String password, {String? captcha}) async {
    await checkEmail(email);
    await _refuseIfGoogle(email);
    await dropGuestSession();
    final res = await _guard(() => _auth.signUp(email: _clean(email), password: password, captchaToken: captcha));
    // Supabase ne dit pas « adresse déjà prise » : il renvoie un compte sans identité.
    final identities = res.user?.identities;
    return identities == null || identities.isNotEmpty;
  }

  /// Renvoie le code d'inscription.
  Future<void> resendSignupCode(String email, {String? captcha}) =>
      _guard(() => _auth.resend(type: OtpType.signup, email: _clean(email), captchaToken: captcha));

  /// Code d'inscription saisi : le compte est confirmé et ouvert.
  /// Le mot de passe est enregistré ici, après le code : l'adresse a pu être inscrite avant par quelqu'un
  /// d'autre, avec son propre mot de passe. Seul celui de la personne qui a reçu le code doit rester.
  Future<void> confirmSignup(String email, String code, String password) async {
    await _guard(() => _auth.verifyOTP(type: OtpType.signup, email: _clean(email), token: code.trim()));
    try {
      await _auth.updateUser(UserAttributes(password: password));
    } catch (e) {
      // « Même mot de passe » : cas normal, c'est déjà le bon.
      if (!(e is AuthException && e.code == 'same_password')) {
        AppLog.warn('Mot de passe non enregistré après le code', e);
        // On n'ouvre pas un livre dont le mot de passe est peut-être celui d'un autre.
        try {
          await _auth.signOut(scope: SignOutScope.local);
        } catch (_) {}
        throw ApiException.rejected(
            userMessage: tr(
                'Ton adresse est confirmée, mais ton mot de passe n\'a pas pu être enregistré. Choisis-le avec « Mot de passe oublié ? ».'));
      }
    }
    await clearCache();
    if (!kIsWeb) unawaited(Push.register());
  }

  /// Connexion par e-mail + mot de passe.
  Future<void> signInWithEmail(String email, String password, {String? captcha}) async {
    await _refuseIfGoogle(email);
    await dropGuestSession();
    await _guard(
        () => _auth.signInWithPassword(email: _clean(email), password: password, captchaToken: captcha));
    await clearCache();
    if (!kIsWeb) unawaited(Push.register());
  }

  /// Mot de passe oublié : un code part par mail.
  Future<void> sendPasswordCode(String email, {String? captcha}) async {
    await _refuseIfGoogle(email);
    await _guard(() => _auth.resetPasswordForEmail(_clean(email), captchaToken: captcha));
  }

  /// Code « mot de passe oublié » + nouveau mot de passe : le compte est ouvert.
  Future<void> resetPassword(String email, String code, String password) async {
    await dropGuestSession();
    await _guard(() => _auth.verifyOTP(type: OtpType.recovery, email: _clean(email), token: code.trim()));
    await _guard(() => _auth.updateUser(UserAttributes(password: password)));
    await clearCache();
    if (!kIsWeb) unawaited(Push.register());
  }

  /// Mode démo : un livre sans compte, privé, texte seul.
  Future<void> startDemo({String? captcha}) async {
    await _guard(() => _auth.signInAnonymously(captchaToken: captcha));
    await clearCache();
  }

  /// Démo → compte e-mail, étape 1 : un code part à cette adresse (le livre reste le même).
  Future<void> upgradeDemoWithEmail(String email) async {
    await checkEmail(email);
    await _refuseIfGoogle(email);
    await _guard(() => _auth.updateUser(UserAttributes(email: _clean(email))));
  }

  /// Démo → compte e-mail, étape 2 : code reçu + mot de passe choisi.
  Future<void> confirmDemoEmail(String email, String code, String password) async {
    await _guard(() => _auth.verifyOTP(type: OtpType.emailChange, email: _clean(email), token: code.trim()));
    await _guard(() => _auth.updateUser(UserAttributes(password: password)));
    await _guard(() => _auth.refreshSession());
    await clearCache();
    if (!kIsWeb) unawaited(Push.register());
  }

  /// Démo → compte Google : le livre démo devient celui du compte Google.
  /// Si ce compte Google a déjà un livre, lève [GoogleHasBook] (le choix revient au lecteur).
  Future<void> upgradeDemoWithGoogle(String webClientId, {String? idToken}) async {
    final token = idToken ?? await _googleIdToken(webClientId);
    await _refuseIfPassword(token);
    try {
      await _auth.linkIdentityWithIdToken(provider: OAuthProvider.google, idToken: token);
    } on AuthException catch (e) {
      if (e.code == 'identity_already_exists' || e.code == 'email_exists') throw GoogleHasBook(token);
      throw _ApiCore._translate(e);
    } on ApiException {
      rethrow;
    } catch (e) {
      throw _ApiCore._isNetwork(e) ? const ApiException.network() : ApiException.server(e.toString());
    }
    await _guard(() => _auth.refreshSession());
    await clearCache();
    if (!kIsWeb) unawaited(Push.register());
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
        userMessage: tr('La connexion Google n\'est pas encore configurée. Réessaie après la prochaine mise à jour.'),
      );
    }
    final google = GoogleSignIn.instance;
    try {
      if (!_googleReady) {
        await google.initialize(serverClientId: webClientId, nonce: GoogleNonce.hashed);
        _googleReady = true;
      }
      final account = await google.authenticate();
      final token = account.authentication.idToken;
      if (token == null) throw ApiException.rejected(userMessage: tr('Google n\'a pas renvoyé d\'identité.'));
      return token;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) throw const ApiException.cancelled();
      throw ApiException.rejected(
          userMessage: tr('La connexion Google n\'a pas abouti.'), details: '${e.code} ${e.description}');
    }
  }

  /// Connexion Google : retrouve le livre relié à ce compte, ou en ouvre un neuf.
  Future<void> signInWithGoogle(String webClientId) => signInWithGoogleToken(webClientId, null);

  /// Même chose avec un jeton déjà obtenu (site web : bouton officiel de Google).
  Future<void> signInWithGoogleToken(String webClientId, String? idToken) async {
    final token = idToken ?? await _googleIdToken(webClientId);
    await _refuseIfPassword(token);
    // Un livre démo ouvert sur ce téléphone est quitté (il sera effacé par le ménage).
    await dropGuestSession();
    try {
      await _guard(
          () => _auth.signInWithIdToken(provider: OAuthProvider.google, idToken: token, nonce: GoogleNonce.raw));
    } on ApiException catch (e) {
      // Jeton sans nonce (ancienne version d'un service Google) : Supabase refuse un nonce qu'il ne
      // trouve pas dans le jeton. On réessaie sans ; un jeton qui en contient un reste vérifié par le serveur.
      if (!(e.details ?? '').toLowerCase().contains('nonce')) rethrow;
      AppLog.warn('Connexion Google sans nonce', e);
      await _guard(() => _auth.signInWithIdToken(provider: OAuthProvider.google, idToken: token));
    }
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
      // Tous les fichiers du dossier, par pages de 100 (list() n'en renvoie que 100 à la fois),
      // sous-dossiers compris.
      final bucket = _db.storage.from(RmthApi.mediaBucket);
      final paths = <String>[];
      final folders = <String>[id];
      while (folders.isNotEmpty) {
        final folder = folders.removeLast();
        for (var offset = 0;; offset += 100) {
          final page = await bucket.list(path: folder, searchOptions: SearchOptions(limit: 100, offset: offset));
          for (final f in page) {
            if (f.id == null) {
              folders.add('$folder/${f.name}'); // un dossier n'a pas d'id
            } else {
              paths.add('$folder/${f.name}');
            }
          }
          if (page.length < 100) break;
        }
      }
      for (var i = 0; i < paths.length; i += 100) {
        await bucket.remove(paths.sublist(i, i + 100 > paths.length ? paths.length : i + 100));
      }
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
      (json) => Person.fromJson(Map<String, dynamic>.from(json as Map), email: myEmail, isAnonymous: isDemo),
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

/// Le compte Google choisi a déjà son propre livre : on ne peut pas y verser le livre démo.
class GoogleHasBook implements Exception {
  const GoogleHasBook(this.idToken);

  /// Jeton déjà obtenu, pour ouvrir ce livre sans redemander Google.
  final String idToken;
}
