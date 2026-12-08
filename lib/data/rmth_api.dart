import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show VoidCallback, compute;
import 'package:flutter/services.dart' show Uint8List;
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/api/api_exception.dart';
import 'models/json.dart';
import 'models/models.dart';
import '../core/utils/app_log.dart';

/// Accès aux données du livre, hébergées sur Supabase (voir `supabase/` à la racine du dépôt).
///
/// Les droits sont vérifiés côté serveur (RLS) : l'app ne voit que ses pages et celles de ses familles.
/// Les lectures gardent leur dernière réponse sur le téléphone : sans réseau, on relit cette copie
/// (lecture hors ligne) et seules l'écriture et les invitations demandent une connexion.
/// Les méthodes d'action renvoient un message éventuel ; sinon l'écran affiche le sien.
class RmthApi {
  RmthApi(this._db, {SharedPreferences? cache, this.onNetworkError, this.onOffline, this.onOnline}) : _cache = cache;

  static const supabaseUrl = 'https://paqejdxlfjlnfszfxbem.supabase.co';
  static const supabaseKey = 'sb_publishable_uCfI_MauhaXvgqo_9Pe1EA_3ZoGj_RK';

  /// À appeler une fois au démarrage (et dans la tâche de fond) avant tout accès.
  static Future<void> init() async {
    try {
      Supabase.instance.client;
    } catch (_) {
      await Supabase.initialize(url: supabaseUrl, anonKey: supabaseKey); // ignore: deprecated_member_use
    }
  }

  final SupabaseClient _db;
  final SharedPreferences? _cache;
  final VoidCallback? onNetworkError;
  final VoidCallback? onOffline;
  final VoidCallback? onOnline;

  GoTrueClient get _auth => _db.auth;

  /// Identifiant du lecteur connecté.
  UserId get myId {
    final user = _auth.currentUser;
    if (user == null || user.isAnonymous) throw ApiException.rejected(userMessage: 'Tu n\'es pas connecté.');
    return user.id;
  }

  // ---------------------------------------------------------------------------
  // Plomberie : erreurs et copies locales
  // ---------------------------------------------------------------------------

  static bool _isNetwork(Object e) =>
      e is SocketException ||
      e is TimeoutException ||
      e is HandshakeException ||
      e is http.ClientException ||
      e is AuthRetryableFetchException;

  /// Traduit les erreurs Supabase en [ApiException] lisibles.
  Future<T> _guard<T>(Future<T> Function() call, {bool silent = false}) async {
    try {
      return await call();
    } on ApiException {
      rethrow;
    } catch (e) {
      if (_isNetwork(e)) {
        AppLog.info('Supabase : pas de réseau ($e)');
        if (!silent) onNetworkError?.call();
        throw const ApiException.network();
      }
      AppLog.warn('Supabase', e);
      throw _translate(e);
    }
  }

  static ApiException _translate(Object e) {
    if (e is PostgrestException) {
      // Erreurs levées par nos fonctions SQL : leur message est déjà rédigé pour l'utilisateur.
      const ours = {'P0002', '42501', '23505', '22023', '28000'};
      if (ours.contains(e.code)) return ApiException.rejected(userMessage: e.message, details: e.code);
      if (e.code == '42501' || e.message.contains('row-level security')) {
        return ApiException.rejected(userMessage: 'Tu n\'as pas le droit de faire ça.', details: e.message);
      }
      if (e.code == '23514') {
        return ApiException.rejected(userMessage: 'Ce texte est vide ou trop long.', details: e.message);
      }
      return ApiException.server('${e.code}: ${e.message}');
    }
    if (e is AuthException) {
      final code = e.code ?? '';
      final message = switch (code) {
        'otp_expired' => 'Ce code n\'est plus valable. Demande-en un nouveau.',
        'email_exists' || 'user_already_exists' =>
          'Cette adresse est déjà reliée à un livre. Utilise « Retrouver mon livre ».',
        'over_email_send_rate_limit' || 'over_request_rate_limit' =>
          'Trop de demandes d\'un coup. Réessaie dans quelques minutes.',
        'otp_disabled' || 'user_not_found' => 'Aucun livre n\'est relié à cette adresse.',
        'email_address_invalid' || 'validation_failed' => 'Cette adresse e-mail ne semble pas valide.',
        'anonymous_provider_disabled' => 'La connexion n\'est pas encore ouverte sur le serveur.',
        'identity_already_exists' => 'Ce compte Google est déjà relié à un autre livre.',
        'provider_disabled' || 'validation_failed_provider' =>
          'La connexion Google n\'est pas encore activée sur le serveur.',
        'manual_linking_disabled' => 'La liaison de compte n\'est pas encore activée sur le serveur.',
        _ => e.statusCode == '403' ? 'Ce code n\'est pas le bon.' : 'La connexion n\'a pas abouti.',
      };
      return ApiException.rejected(userMessage: message, details: '$code ${e.message}');
    }
    return ApiException.server(e.toString());
  }

  // Les grosses copies (pages du livre, catalogue) sont codées et décodées hors du fil
  // principal, pour ne pas figer l'écran au démarrage quand le livre grossit.
  static const _bigJson = 64 * 1024;

  static Future<Object?> _decode(String text) =>
      text.length > _bigJson ? compute(_jsonDecode, text) : Future.value(jsonDecode(text));

  static Future<String> _encode(Object? json) async {
    final small = json is! List || json.length < 200;
    return small ? jsonEncode(json) : compute(_jsonEncode, json);
  }

  /// Lecture avec copie locale : [fetch] renvoie des données JSON (listes ou objets).
  Future<T> _read<T>(String key, Future<Object?> Function() fetch, T Function(Object? json) parse) async {
    final cache = _cache;
    final cacheKey = 'cache_$key';
    final cached = cache?.getString(cacheKey);
    try {
      final json = await _guard(fetch, silent: cached != null);
      await cache?.setString(cacheKey, await _encode(json));
      onOnline?.call();
      return parse(json);
    } on ApiException catch (e) {
      if (!e.isNetwork || cached == null) rethrow;
      onOffline?.call();
      return parse(await _decode(cached));
    }
  }

  /// Vide les copies locales (réglage « Vider le cache »).
  Future<void> clearCache() async {
    final cache = _cache;
    if (cache == null) return;
    for (final key in cache.getKeys().where((k) => k.startsWith('cache_')).toList()) {
      await cache.remove(key);
    }
    // Photos gardées sur le téléphone.
    try {
      await DefaultCacheManager().emptyCache();
    } catch (e) {
      AppLog.warn('Cache des photos non vidé', e);
    }
  }

  // ---------------------------------------------------------------------------
  // Compte
  // ---------------------------------------------------------------------------

  /// Connecté avec un compte Google ? (les anciens livres invités/anonymes ne comptent plus).
  bool get isSignedIn {
    final user = _auth.currentUser;
    return user != null && !user.isAnonymous;
  }

  /// Ferme une ancienne session invitée (anonyme) restée sur le téléphone : seule Google ouvre un livre.
  Future<void> dropGuestSession() async {
    if (_auth.currentUser?.isAnonymous ?? false) {
      try {
        await _auth.signOut(scope: SignOutScope.local);
      } catch (_) {}
    }
  }

  /// Adresse du compte Google relié au livre.
  String get myEmail => _auth.currentUser?.email ?? '';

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
      throw ApiException.rejected(userMessage: 'La connexion Google n\'a pas abouti.', details: '${e.code} ${e.description}');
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
      final files = await _db.storage.from(mediaBucket).list(path: id);
      if (files.isNotEmpty) await _db.storage.from(mediaBucket).remove([for (final f in files) '$id/${f.name}']);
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
  // Configuration à distance
  // ---------------------------------------------------------------------------

  Future<AppConfig> getConfig() => _read(
        'config',
        () => _db.from('app_config').select('key, value'),
        (json) => AppConfig.fromRows(asJsonList(json)),
      );

  /// Plantage remonté par l'app (jamais le contenu des pages). Ne lève jamais d'erreur.
  Future<void> sendCrash(String error, String stack, {required String appVersion, required String device}) async {
    if (!isSignedIn) return;
    String cut(String v, int n) => v.length > n ? v.substring(0, n) : v;
    try {
      await _db.from('crash_reports').insert({
        'error': cut(error, 2000),
        'stack': cut(stack, 8000),
        'app_version': cut(appVersion, 40),
        'device': cut(device, 200),
      });
    } catch (e) {
      AppLog.info('Plantage non envoyé : $e');
    }
  }

  // ---------------------------------------------------------------------------
  // Administration (signalements, plantages, place utilisée) : réservé à l'administrateur
  // ---------------------------------------------------------------------------

  // Banc d'essai des sons (bucket public « sounds », rangé par emplacement : page/…, papy/…).

  Future<List<String>> listSounds(String slot) => _guard(() async {
        final files = await _db.storage.from('sounds').list(path: slot);
        return [
          for (final f in files)
            if (f.id != null && !f.name.startsWith('.')) '$slot/${f.name}',
        ]..sort();
      });

  /// Dépose un son ; renvoie son chemin. Un nom déjà pris reçoit un suffixe (les téléphones
  /// gardent les sons par nom : remplacer un fichier ne serait pas vu).
  Future<String> uploadSound(String slot, String fileName, Uint8List bytes) async {
    final clean = fileName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9._-]+'), '-');
    final dot = clean.lastIndexOf('.');
    final base = dot > 0 ? clean.substring(0, dot) : clean;
    final ext = dot > 0 ? clean.substring(dot + 1) : 'wav';
    final existing = await listSounds(slot);
    var path = '$slot/$base.$ext';
    for (var i = 2; existing.contains(path); i++) {
      path = '$slot/$base-$i.$ext';
    }
    final type = switch (ext) { 'mp3' => 'audio/mpeg', 'ogg' => 'audio/ogg', 'm4a' || 'aac' => 'audio/mp4', _ => 'audio/wav' };
    await _guard(() => _db.storage.from('sounds').uploadBinary(path, bytes, fileOptions: FileOptions(contentType: type)));
    return path;
  }

  /// Choix des sons pour tout le monde (réservé à l'administrateur).
  Future<void> setSounds(Map<String, dynamic> choice) =>
      _guard(() => _db.rpc('admin_set_sounds', params: {'choice': choice}));

  Future<bool> isAppAdmin() async {
    try {
      return await _db.rpc('is_app_admin') == true;
    } catch (_) {
      return false;
    }
  }

  Future<List<AdminReport>> adminReports() async {
    final rows = await _guard(() => _db.rpc('admin_reports'));
    return asJsonList(rows).map(AdminReport.fromJson).toList();
  }

  Future<void> handleReport(int reportId, {required bool remove}) =>
      _guard(() => _db.rpc('admin_handle_report', params: {'p_report_id': reportId, 'p_remove': remove}));

  Future<List<CrashReport>> adminCrashes() async {
    final rows = await _guard(() => _db.rpc('admin_crashes'));
    return asJsonList(rows).map(CrashReport.fromJson).toList();
  }

  Future<void> clearCrashes() => _guard(() => _db.rpc('admin_clear_crashes'));

  Future<AdminStats> adminStats() async {
    final rows = asJsonList(await _guard(() => _db.rpc('admin_storage')));
    return rows.isEmpty ? const AdminStats() : AdminStats.fromJson(rows.first);
  }

  /// Lien https à envoyer par SMS ou WhatsApp : il ouvre l'app sur « Rejoindre », ou le téléchargement.
  static String invitationLink(String code) => '$supabaseUrl/functions/v1/invitation?code=$code';

  Future<void> sendFeedback(String message, {required String appVersion, required String device}) =>
      _guard(() => _db.from('feedback').insert({'message': message.trim(), 'app_version': appVersion, 'device': device}));

  // ---------------------------------------------------------------------------
  // Catalogue
  // ---------------------------------------------------------------------------

  /// Le catalogue n'est retéléchargé que si sa version a changé sur le serveur.
  Future<T> _catalogRead<T>(String key, String version, Future<Object?> Function() fetch, T Function(Object? json) parse) async {
    final cache = _cache;
    final cached = cache?.getString('cache_$key');
    if (version.isNotEmpty && cached != null && cache?.getString('catalog_version_$key') == version) {
      return parse(await _decode(cached));
    }
    final result = await _read(key, fetch, parse);
    if (version.isNotEmpty) await cache?.setString('catalog_version_$key', version);
    return result;
  }

  Future<List<Category>> getCategories({String version = ''}) => _catalogRead(
        'categories',
        version,
        () => _db.from('categories').select().order('position').order('id'),
        (json) => asJsonList(json).map(Category.fromJson).toList(),
      );

  Future<List<Question>> getQuestions({String version = ''}) => _catalogRead(
        'questions',
        version,
        () => _db.from('questions').select().order('position').order('id'),
        (json) => asJsonList(json).map(Question.fromJson).toList(),
      );

  /// Questions du catalogue marquées « je ne suis pas concerné ».
  Future<Set<int>> getSkippedQuestions() => _read(
        'skipped_$myId',
        () => _db.from('skipped_questions').select('question_id').eq('user_id', myId),
        (json) => {for (final r in asJsonList(json)) asInt(r['question_id'])},
      );

  Future<void> setSkipped(int questionId, bool skipped) async {
    final id = myId;
    await _guard(() => skipped
        ? _db.from('skipped_questions').upsert({'user_id': id, 'question_id': questionId})
        : _db.from('skipped_questions').delete().eq('user_id', id).eq('question_id', questionId));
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
    await _guard(() => _db.from('profiles').update({'firstname': firstname.trim(), 'lastname': lastname.trim()}).eq('id', id));
    return null;
  }

  /// Champs libres du profil : couverture, anniversaire, petit profil.
  Future<void> updateProfile(Map<String, Object?> fields) =>
      _guard(() => _db.from('profiles').update(fields).eq('id', myId));


  // ---------------------------------------------------------------------------
  // Pages
  // ---------------------------------------------------------------------------

  /// Mes pages et celles de mes familles (le serveur filtre).
  /// Pages lisibles, synchronisées par différences : on ne redemande que les pages modifiées
  /// depuis la dernière fois (updated_at), plus celles devenues lisibles sans être modifiées
  /// (capsule ouverte, nouvelle famille) ; celles qui ne sont plus lisibles sont retirées.
  /// Le serveur ne renvoie pas plus de 1 000 lignes d'un coup : on lit par tranches.
  Future<List<Answer>> getAnswers() {
    final key = 'answers_$myId';
    return _read(key, () => _syncAnswers(key), (json) => asJsonList(json).map(Answer.fromJson).toList());
  }

  static const _pageSize = 1000;

  Future<List<Object?>> _allRows(PostgrestTransformBuilder<List<Map<String, dynamic>>> Function() query) async {
    final rows = <Object?>[];
    for (var from = 0;; from += _pageSize) {
      final chunk = await query().range(from, from + _pageSize - 1);
      rows.addAll(chunk);
      if (chunk.length < _pageSize) return rows;
    }
  }

  Future<Object?> _syncAnswers(String key) async {
    final cachedText = _cache?.getString('cache_$key');
    List<Json> cached = const [];
    if (cachedText != null) {
      try {
        cached = [for (final r in asJsonList(await _decode(cachedText))) r];
      } catch (e) {
        AppLog.warn('Copie locale des pages illisible', e);
      }
    }
    // Première fois (ou copie illisible) : tout lire.
    if (cached.isEmpty) return _allRows(() => _db.from('answers').select(Answer.columns).order('id'));

    DateTime? newest;
    for (final r in cached) {
      final d = asDate(r['updated_at']);
      if (d != null && (newest == null || d.isAfter(newest))) newest = d;
    }
    // Deux minutes de marge pour les horloges et les écritures concurrentes.
    final since = (newest ?? DateTime.fromMillisecondsSinceEpoch(0)).subtract(const Duration(minutes: 2));

    final ids = {
      for (final r in await _allRows(() => _db.from('answers').select('id').order('id'))) asInt((r as Map)['id']),
    };
    final changed = await _allRows(() => _db
        .from('answers')
        .select(Answer.columns)
        .gt('updated_at', since.toUtc().toIso8601String())
        .order('id'));
    final byId = <int, Object?>{
      for (final r in cached)
        if (ids.contains(asInt(r['id']))) asInt(r['id']): r,
      for (final r in changed) asInt((r as Map)['id']): r,
    };
    final missing = ids.where((id) => !byId.containsKey(id)).toList();
    for (var i = 0; i < missing.length; i += 200) {
      final part = missing.sublist(i, math.min(i + 200, missing.length));
      for (final r in await _db.from('answers').select(Answer.columns).inFilter('id', part)) {
        byId[asInt(r['id'])] = r;
      }
    }
    return byId.values.toList();
  }

  /// Questions posées par la famille, visibles pour moi.
  Future<List<Question>> getCustomQuestions() => _read(
        'custom_questions_$myId',
        () => _allRows(() => _db.from('custom_questions').select().order('created_at').order('id')),
        (json) => asJsonList(json).map(Question.custom).toList(),
      );

  Future<void> askQuestion(UserId targetId, String text) =>
      _guard(() => _db.from('custom_questions').insert({'target_id': targetId, 'text': text.trim()}));

  Future<void> deleteCustomQuestion(int customId) =>
      _guard(() => _db.from('custom_questions').delete().eq('id', customId));

  /// Écrit ou remplace ma page pour [questionId] ; renvoie son id.
  /// [toldAloud] : page racontée à voix haute (son enregistrement remplace le texte).
  Future<int> saveAnswer(
    int questionId,
    String text, {
    PageDetails details = const PageDetails(),
    bool toldAloud = false,
  }) async {
    final id = myId;
    final custom = questionId < 0;
    final row = <String, Object?>{
      'user_id': id,
      if (custom) 'custom_question_id': -questionId else 'question_id': questionId,
      'text': toldAloud ? '' : text,
      'told_aloud': toldAloud,
      'deleted_at': null,
      ...details.toJson(),
    };
    final saved = await _guard(() => _db
        .from('answers')
        .upsert(row, onConflict: custom ? 'user_id,custom_question_id' : 'user_id,question_id')
        .select('id')
        .single());
    return asInt(saved['id']);
  }

  /// Met la page à la corbeille (effacée pour de bon au bout de 30 jours).
  Future<String?> deleteAnswer(int answerId) async {
    await _guard(() => _db.from('answers').update({'deleted_at': DateTime.now().toUtc().toIso8601String()}).eq('id', answerId));
    return null;
  }

  Future<void> restoreAnswer(int answerId) => _guard(() => _db.from('answers').update({'deleted_at': null}).eq('id', answerId));

  Future<void> purgeAnswer(int answerId) => _guard(() => _db.from('answers').delete().eq('id', answerId));

  /// Met toutes mes pages à la corbeille, renvoie leur nombre.
  Future<int> deleteAllMyAnswers() async {
    final id = myId;
    final rows = await _guard(() => _db
        .from('answers')
        .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
        .eq('user_id', id)
        .isFilter('deleted_at', null)
        .select('id'));
    return rows.length;
  }


  // ---------------------------------------------------------------------------
  // Brouillons sur le serveur
  // ---------------------------------------------------------------------------

  Future<List<ServerDraft>> getDrafts() => _read(
        'drafts_$myId',
        () => _db.from('drafts').select('question_key, text, updated_at'),
        (json) => asJsonList(json).map(ServerDraft.fromJson).toList(),
      );

  Future<void> saveDraft(int questionId, String text) => _guard(
        () => text.trim().isEmpty
            ? _db.from('drafts').delete().eq('user_id', myId).eq('question_key', questionId)
            : _db.from('drafts').upsert({
                'user_id': myId,
                'question_key': questionId,
                'text': text,
                'updated_at': DateTime.now().toUtc().toIso8601String(),
              }),
        silent: true,
      );

  // ---------------------------------------------------------------------------
  // Réactions, petits mots, signalements
  // ---------------------------------------------------------------------------

  Future<List<Reaction>> getReactions() => _read(
        'reactions_$myId',
        () => _allRows(() => _db.from('reactions').select('answer_id, user_id, kind').order('answer_id').order('user_id')),
        (json) => asJsonList(json).map(Reaction.fromJson).toList(),
      );

  Future<void> react(int answerId, ReactionKind? kind) => _guard(() => kind == null
      ? _db.from('reactions').delete().eq('answer_id', answerId).eq('user_id', myId)
      : _db.from('reactions').upsert({'answer_id': answerId, 'user_id': myId, 'kind': kind.name}));

  Future<List<PageComment>> getComments() => _read(
        'comments_$myId',
        () => _allRows(() => _db.from('comments').select().order('created_at').order('id')),
        (json) => asJsonList(json).map(PageComment.fromJson).toList(),
      );

  Future<void> addComment(int answerId, String text, {bool isVersion = false}) =>
      _guard(() => _db.from('comments').insert({'answer_id': answerId, 'text': text.trim(), 'is_version': isVersion}));

  Future<void> deleteComment(int commentId) => _guard(() => _db.from('comments').delete().eq('id', commentId));

  Future<void> report({int? commentId, int? answerId, required String text, String reason = ''}) =>
      _guard(() => _db.from('reports').insert({
            'comment_id': commentId,
            'answer_id': answerId,
            'reported_text': text,
            'reason': reason,
          }));

  // ---------------------------------------------------------------------------
  // Photos et enregistrements
  // ---------------------------------------------------------------------------

  static const mediaBucket = 'media';

  Future<List<MediaItem>> getMedia() => _read(
        'media_$myId',
        () => _allRows(() => _db.from('media').select().order('answer_id').order('position').order('id')),
        (json) => asJsonList(json).map(MediaItem.fromJson).toList(),
      );

  /// Fichiers d'une page, lus directement sur le serveur (sans copie locale).
  Future<List<MediaItem>> getMediaOf(int answerId) async {
    final rows = await _guard(() => _db.from('media').select().eq('answer_id', answerId).order('position'));
    return asJsonList(rows).map(MediaItem.fromJson).toList();
  }

  /// Vérifie qu'il reste de la place pour [incoming] octets dans mon livre.
  /// Si ce n'est pas le cas, une demande de place est envoyée (une seule fois) :
  /// renvoie 'ok', 'pending' (demande en attente) ou 'refused', avec les octets utilisés et la limite.
  Future<MediaSpace> checkMediaSpace(int incoming) async {
    final res = await _guard(() => _db.functions.invoke('media-quota', body: {
          'owner': myId,
          'incoming': incoming,
        }));
    final data = res.data is Map ? res.data as Map : const {};
    return MediaSpace(
      status: data['status'] as String? ?? 'ok',
      used: (data['used'] as num?)?.toInt() ?? 0,
      limit: (data['limit'] as num?)?.toInt() ?? 0,
    );
  }

  /// Envoie un fichier dans le dossier de mon livre ; renvoie son chemin.
  Future<String> uploadFile(Uint8List bytes, {required String extension, required String contentType}) async {
    final folder = myId;
    final name = '${DateTime.now().microsecondsSinceEpoch}.$extension';
    final path = '$folder/$name';
    await _guard(() => _db.storage
        .from(mediaBucket)
        .uploadBinary(path, bytes, fileOptions: FileOptions(contentType: contentType, upsert: true)));
    return path;
  }

  Future<void> addMedia(
    int answerId,
    MediaKind kind,
    String path, {
    int? durationMs,
    int position = 0,
    String caption = '',
    int? takenYear,
    List<int>? waveform,
  }) =>
      _guard(() => _db.from('media').insert({
            'answer_id': answerId,
            'user_id': myId,
            'kind': kind.name,
            'path': path,
            'duration_ms': durationMs,
            'position': position,
            if (caption.trim().isNotEmpty) 'caption': caption.trim(),
            if (takenYear != null) 'taken_year': takenYear,
            if (waveform != null && waveform.isNotEmpty) 'waveform': waveform,
          }));

  /// Légende et année d'une photo déjà enregistrée.
  Future<void> updateMedia(String mediaId, {required String caption, int? takenYear}) => _guard(() => _db
      .from('media')
      .update({'caption': caption.trim().isEmpty ? null : caption.trim(), 'taken_year': takenYear}).eq('id', mediaId));

  Future<void> deleteMedia(MediaItem item) async {
    await _guard(() => _db.from('media').delete().eq('id', item.id));
    try {
      await _db.storage.from(mediaBucket).remove([item.path]);
    } catch (e) {
      AppLog.warn('Fichier non effacé', e);
    }
  }

  final _signed = <String, (String, DateTime)>{};

  /// Adresse temporaire (une heure) pour afficher ou écouter un fichier.
  Future<String> fileUrl(String path) async {
    final known = _signed[path];
    if (known != null && known.$2.isAfter(DateTime.now())) return known.$1;
    final url = await _guard(() => _db.storage.from(mediaBucket).createSignedUrl(path, 3600));
    _signed[path] = (url, DateTime.now().add(const Duration(minutes: 50)));
    return url;
  }

  // ---------------------------------------------------------------------------
  // Fil d'activité, capsules, liens de lecture
  // ---------------------------------------------------------------------------

  Future<List<ActivityEvent>> getActivity({DateTime? since, int limit = 100}) => _read(
        'activity_$myId',
        () => _db.rpc('my_activity', params: {
          'p_since': (since ?? DateTime.now().subtract(const Duration(days: 30))).toUtc().toIso8601String(),
          'p_limit': limit,
        }),
        (json) => asJsonList(json).map(ActivityEvent.fromJson).toList(),
      );

  Future<List<Capsule>> getCapsules() => _read(
        'capsules_$myId',
        () => _db.rpc('sealed_capsules'),
        (json) => asJsonList(json).map(Capsule.fromJson).toList(),
      );


  // ---------------------------------------------------------------------------
  // Parentés
  // ---------------------------------------------------------------------------

  Future<List<Relation>> getRelations() => _read(
        'relations_$myId',
        () => _allRows(() => _db.from('relations').select().order('user_id').order('related_id')),
        (json) => asJsonList(json).map(Relation.fromJson).toList(),
      );

  Future<void> setRelation(UserId relatedId, String relation) => _guard(() => relation.trim().isEmpty
      ? _db.from('relations').delete().eq('user_id', myId).eq('related_id', relatedId)
      : _db.from('relations').upsert({'user_id': myId, 'related_id': relatedId, 'relation': relation.trim()}));

  // ---------------------------------------------------------------------------
  // Familles
  // ---------------------------------------------------------------------------

  Future<List<Family>> getFamilies() => _read(
        'families_$myId',
        () => _db
            .from('families')
            .select('id, name, owner_id, created_at, family_members(joined_at, role, profiles(*))')
            .order('created_at'),
        (json) => asJsonList(json).map(Family.fromJson).toList(),
      );

  Future<String?> createFamily(String name) async {
    await _guard(() => _db.rpc('create_family', params: {'p_name': name.trim()}));
    return null;
  }

  Future<String?> inviteToFamily(int familyId, String readerCode) async {
    await _guard(() => _db.rpc('invite_to_family', params: {'p_family_id': familyId, 'p_reader_code': readerCode}));
    return null;
  }

  Future<String?> leaveFamily(int familyId) async {
    await _guard(() => _db.rpc('leave_family', params: {'p_family_id': familyId}));
    return null;
  }

  Future<String?> removeMember(int familyId, UserId memberId) async {
    await _guard(() => _db.rpc('remove_member', params: {'p_family_id': familyId, 'p_user_id': memberId}));
    return null;
  }

  Future<void> setMemberRole(int familyId, UserId memberId, String role) => _guard(
      () => _db.rpc('set_member_role', params: {'p_family_id': familyId, 'p_user_id': memberId, 'p_role': role}));

  /// Code à partager pour rejoindre la famille (valable 30 jours).
  Future<String> familyCode(int familyId) async {
    final code = await _guard(() => _db.rpc('family_code', params: {'p_family_id': familyId}));
    return code.toString();
  }

  Future<int> joinWithCode(String code) async {
    final id = await _guard(() => _db.rpc('join_family_with_code', params: {'p_code': code}));
    return asInt(id);
  }

  // ---------------------------------------------------------------------------
  // Invitations
  // ---------------------------------------------------------------------------

  Future<List<Invitation>> getIncomingInvitations() {
    final id = myId;
    return _read(
      'invitations_$id',
      () => _db
          .from('invitations')
          .select('id, family_id, inviter_id, created_at, families(name), inviter:profiles!inviter_id(*)')
          .eq('invitee_id', id)
          .order('created_at'),
      (json) => asJsonList(json).map(Invitation.fromJson).toList(),
    );
  }

  Future<String?> acceptInvitation(int invitationId) async {
    await _guard(() => _db.rpc('accept_invitation', params: {'p_invitation_id': invitationId}));
    return null;
  }

  Future<String?> declineInvitation(int invitationId) async {
    await _guard(() => _db.rpc('decline_invitation', params: {'p_invitation_id': invitationId}));
    return null;
  }
}

/// Place occupée par les photos et voix d'un livre.
class MediaSpace {
  const MediaSpace({required this.status, required this.used, required this.limit});
  final String status;
  final int used;
  final int limit;
  bool get ok => status == 'ok';
  static String mb(int bytes) => '${(bytes / 1048576).round()} Mo';
}

/// Un signalement, vu par l'administrateur.
class AdminReport {
  const AdminReport({
    required this.id,
    required this.status,
    this.createdAt,
    this.reason = '',
    this.text = '',
    this.commentId,
    this.author = '',
    this.reporter = '',
  });

  factory AdminReport.fromJson(Json json) => AdminReport(
        id: asInt(json['id']),
        status: asString(json['status'], 'open'),
        createdAt: asDate(json['created_at']),
        reason: asString(json['reason']),
        text: asString(json['comment_text'], asString(json['reported_text'])),
        commentId: json['comment_id'] == null ? null : asInt(json['comment_id']),
        author: asString(json['comment_author']),
        reporter: asString(json['reporter']),
      );

  final int id;

  /// open, removed ou ignored.
  final String status;
  final DateTime? createdAt;
  final String reason;
  final String text;
  final int? commentId;
  final String author;
  final String reporter;

  bool get isOpen => status == 'open';
}

class CrashReport {
  const CrashReport({required this.id, required this.error, this.stack = '', this.createdAt, this.appVersion = '', this.device = ''});

  factory CrashReport.fromJson(Json json) => CrashReport(
        id: asInt(json['id']),
        error: asString(json['error']),
        stack: asString(json['stack']),
        createdAt: asDate(json['created_at']),
        appVersion: asString(json['app_version']),
        device: asString(json['device']),
      );

  final int id;
  final String error;
  final String stack;
  final DateTime? createdAt;
  final String appVersion;
  final String device;
}

/// Place occupée sur le serveur (offre gratuite : 1 Go) et compteurs de l'administrateur.
class AdminStats {
  const AdminStats({this.usedBytes = 0, this.files = 0, this.openReports = 0, this.crashesThisWeek = 0});

  factory AdminStats.fromJson(Json json) => AdminStats(
        usedBytes: asInt(json['used_bytes'], 0),
        files: asInt(json['files'], 0),
        openReports: asInt(json['open_reports'], 0),
        crashesThisWeek: asInt(json['crashes_7d'], 0),
      );

  static const freeBytes = 1024 * 1048576;

  final int usedBytes;
  final int files;
  final int openReports;
  final int crashesThisWeek;

  double get usedShare => usedBytes / freeBytes;
}

Object? _jsonDecode(String text) => jsonDecode(text);
String _jsonEncode(Object? json) => jsonEncode(json);
