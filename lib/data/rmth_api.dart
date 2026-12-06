import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show VoidCallback, debugPrint;
import 'package:flutter/services.dart' show Uint8List;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/api/api_exception.dart';
import 'models/json.dart';
import 'models/models.dart';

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
    if (user == null) throw ApiException.rejected(userMessage: 'Tu n\'es pas connecté.');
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
        debugPrint('Supabase : pas de réseau ($e)');
        if (!silent) onNetworkError?.call();
        throw const ApiException.network();
      }
      debugPrint('Supabase : $e');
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

  /// Lecture avec copie locale : [fetch] renvoie des données JSON (listes ou objets).
  Future<T> _read<T>(String key, Future<Object?> Function() fetch, T Function(Object? json) parse) async {
    final cache = _cache;
    final cacheKey = 'cache_$key';
    final cached = cache?.getString(cacheKey);
    try {
      final json = await _guard(fetch, silent: cached != null);
      await cache?.setString(cacheKey, jsonEncode(json));
      onOnline?.call();
      return parse(json);
    } on ApiException catch (e) {
      if (!e.isNetwork || cached == null) rethrow;
      onOffline?.call();
      return parse(jsonDecode(cached));
    }
  }

  /// Vide les copies locales (réglage « Vider le cache »).
  Future<void> clearCache() async {
    final cache = _cache;
    if (cache == null) return;
    for (final key in cache.getKeys().where((k) => k.startsWith('cache_')).toList()) {
      await cache.remove(key);
    }
  }

  // ---------------------------------------------------------------------------
  // Compte
  // ---------------------------------------------------------------------------

  /// Ouvre une session : celle gardée sur le téléphone, sinon un nouveau livre anonyme.
  Future<void> ensureSignedIn() async {
    if (_auth.currentSession != null) return;
    await _guard(() => _auth.signInAnonymously());
  }

  /// Adresse du compte Google relié au livre (vide tant qu'il n'y en a pas).
  String get myEmail => _auth.currentUser?.email ?? '';

  /// Livre anonyme : perdu si l'app est désinstallée, tant qu'aucun compte Google n'est relié.
  bool get isAnonymous => _auth.currentUser?.isAnonymous ?? true;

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

  /// « Sauvegarder mon livre » : relie le compte Google au livre actuel, sans rien recopier.
  /// Renvoie faux si ce compte Google est déjà relié à un autre livre.
  Future<bool> linkGoogle(String webClientId) async {
    final token = await _googleIdToken(webClientId);
    try {
      await _guard(() => _auth.linkIdentityWithIdToken(provider: OAuthProvider.google, idToken: token));
      await _guard(() => _auth.refreshSession());
      return true;
    } on ApiException catch (e) {
      if ((e.details ?? '').contains('identity_already_exists')) {
        _pendingGoogleToken = token;
        return false;
      }
      rethrow;
    }
  }

  String? _pendingGoogleToken;

  /// « Retrouver mon livre » : ce téléphone passe sur le livre relié à ce compte Google.
  Future<void> signInWithGoogle(String webClientId) async {
    final token = _pendingGoogleToken ?? await _googleIdToken(webClientId);
    _pendingGoogleToken = null;
    await _guard(() => _auth.signInWithIdToken(provider: OAuthProvider.google, idToken: token));
    await clearCache();
  }

  /// Supprime le compte et tout ce qu'il contient, puis repart sur un livre neuf.
  Future<void> deleteMyAccount() async {
    final id = myId;
    try {
      final files = await _db.storage.from(mediaBucket).list(path: id);
      if (files.isNotEmpty) await _db.storage.from(mediaBucket).remove([for (final f in files) '$id/${f.name}']);
    } catch (e) {
      debugPrint('Fichiers non effacés : $e');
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
          'versions': await _db.from('answer_versions').select('answer_id, text, created_at'),
          'brouillons': await _db.from('drafts').select(),
          'questions_posees': await _db.from('custom_questions').select().or('asker_id.eq.$id,target_id.eq.$id'),
          'petits_mots': await _db.from('comments').select().eq('user_id', id),
          'reactions': await _db.from('reactions').select().eq('user_id', id),
          'fichiers': await _db.from('media').select().eq('user_id', id),
          'familles': await _db.from('family_members').select('role, joined_at, families(name)').eq('user_id', id),
          'parentes': await _db.from('relations').select().eq('user_id', id),
          'liens_de_lecture': await _db.from('share_links').select(),
        });
    return const JsonEncoder.withIndent('  ').convert(data);
  }

  /// Note la visite (gardien, ménage des livres abandonnés).
  Future<void> touchMe() async {
    try {
      await _db.rpc('touch_me');
    } catch (_) {}
  }

  // ---------------------------------------------------------------------------
  // Configuration à distance
  // ---------------------------------------------------------------------------

  Future<AppConfig> getConfig() => _read(
        'config',
        () => _db.from('app_config').select('key, value'),
        (json) => AppConfig.fromRows(asJsonList(json)),
      );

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
      return parse(jsonDecode(cached));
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

  Future<List<Pack>> getPacks({String version = ''}) => _catalogRead(
        'packs',
        version,
        () => _db.from('packs').select().order('position'),
        (json) => asJsonList(json).map(Pack.fromJson).toList(),
      );

  Future<Set<int>> getMyPacks() => _read(
        'my_packs_$myId',
        () => _db.from('user_packs').select('pack_id').eq('user_id', myId),
        (json) => {for (final r in asJsonList(json)) asInt(r['pack_id'])},
      );

  Future<void> setPack(int packId, bool enabled, {UserId? forUser}) async {
    final id = forUser ?? myId;
    await _guard(() => enabled
        ? _db.from('user_packs').upsert({'user_id': id, 'pack_id': packId})
        : _db.from('user_packs').delete().eq('user_id', id).eq('pack_id', packId));
  }

  // ---------------------------------------------------------------------------
  // Lecteur
  // ---------------------------------------------------------------------------

  Future<Person> getMe() {
    final id = myId;
    return _read(
      'me_$id',
      () => _db.from('profiles').select().eq('id', id).single(),
      (json) => Person.fromJson(Map<String, dynamic>.from(json as Map), email: myEmail, isAnonymous: isAnonymous),
    );
  }

  Future<String?> updateMe(String firstname, String lastname, {UserId? forUser}) async {
    final id = forUser ?? myId;
    await _guard(() => _db.from('profiles').update({'firstname': firstname.trim(), 'lastname': lastname.trim()}).eq('id', id));
    return null;
  }

  /// Champs libres du profil : couverture, anniversaire, petit profil.
  Future<void> updateProfile(Map<String, Object?> fields, {UserId? forUser}) =>
      _guard(() => _db.from('profiles').update(fields).eq('id', forUser ?? myId));

  Future<void> setGuardian(UserId? guardianId) =>
      _guard(() => _db.rpc('set_guardian', params: {'p_guardian_id': guardianId}));

  // ---------------------------------------------------------------------------
  // Pages
  // ---------------------------------------------------------------------------

  /// Mes pages et celles de mes familles (le serveur filtre).
  Future<List<Answer>> getAnswers() => _read(
        'answers_$myId',
        () => _db.from('answers').select(Answer.columns),
        (json) => asJsonList(json).map(Answer.fromJson).toList(),
      );

  /// Questions posées par la famille, visibles pour moi.
  Future<List<Question>> getCustomQuestions() => _read(
        'custom_questions_$myId',
        () => _db.from('custom_questions').select().order('created_at'),
        (json) => asJsonList(json).map(Question.custom).toList(),
      );

  Future<void> askQuestion(UserId targetId, String text) =>
      _guard(() => _db.from('custom_questions').insert({'target_id': targetId, 'text': text.trim()}));

  Future<void> deleteCustomQuestion(int customId) =>
      _guard(() => _db.from('custom_questions').delete().eq('id', customId));

  /// Écrit ou remplace la page de [forUser] (moi par défaut) pour [questionId] ; renvoie son id.
  Future<int> saveAnswer(int questionId, String text, {PageDetails details = const PageDetails(), UserId? forUser}) async {
    final id = forUser ?? myId;
    final custom = questionId < 0;
    final row = <String, Object?>{
      'user_id': id,
      if (custom) 'custom_question_id': -questionId else 'question_id': questionId,
      'text': text,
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

  Future<List<AnswerVersion>> getVersions(int answerId) async {
    final rows = await _guard(() => _db.from('answer_versions').select().eq('answer_id', answerId).order('id', ascending: false));
    return asJsonList(rows).map(AnswerVersion.fromJson).toList();
  }

  Future<void> restoreVersion(int answerId, String text) =>
      _guard(() => _db.from('answers').update({'text': text}).eq('id', answerId));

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
        () => _db.from('reactions').select('answer_id, user_id, kind'),
        (json) => asJsonList(json).map(Reaction.fromJson).toList(),
      );

  Future<void> react(int answerId, ReactionKind? kind) => _guard(() => kind == null
      ? _db.from('reactions').delete().eq('answer_id', answerId).eq('user_id', myId)
      : _db.from('reactions').upsert({'answer_id': answerId, 'user_id': myId, 'kind': kind.name}));

  Future<List<PageComment>> getComments() => _read(
        'comments_$myId',
        () => _db.from('comments').select().order('created_at'),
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
        () => _db.from('media').select().order('position'),
        (json) => asJsonList(json).map(MediaItem.fromJson).toList(),
      );

  /// Envoie un fichier dans le dossier du livre [owner] ; renvoie son chemin.
  Future<String> uploadFile(Uint8List bytes, {required String extension, required String contentType, UserId? owner}) async {
    final folder = owner ?? myId;
    final name = '${DateTime.now().microsecondsSinceEpoch}.$extension';
    final path = '$folder/$name';
    await _guard(() => _db.storage
        .from(mediaBucket)
        .uploadBinary(path, bytes, fileOptions: FileOptions(contentType: contentType, upsert: true)));
    return path;
  }

  Future<void> addMedia(int answerId, MediaKind kind, String path, {int? durationMs, int position = 0, UserId? owner}) =>
      _guard(() => _db.from('media').insert({
            'answer_id': answerId,
            'user_id': owner ?? myId,
            'kind': kind.name,
            'path': path,
            'duration_ms': durationMs,
            'position': position,
          }));

  Future<void> deleteMedia(MediaItem item) async {
    await _guard(() => _db.from('media').delete().eq('id', item.id));
    try {
      await _db.storage.from(mediaBucket).remove([item.path]);
    } catch (e) {
      debugPrint('Fichier non effacé : $e');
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

  Future<List<ShareLink>> getShareLinks() async {
    final rows = await _guard(() => _db.from('share_links').select().eq('user_id', myId).order('created_at'));
    return asJsonList(rows).map(ShareLink.fromJson).toList();
  }

  Future<ShareLink> createShareLink({int? answerId, Duration? validFor}) async {
    final row = await _guard(() => _db
        .from('share_links')
        .insert({
          'answer_id': answerId,
          if (validFor != null) 'expires_at': DateTime.now().add(validFor).toUtc().toIso8601String(),
        })
        .select()
        .single());
    return ShareLink.fromJson(row);
  }

  Future<void> deleteShareLink(String token) => _guard(() => _db.from('share_links').delete().eq('token', token));

  // ---------------------------------------------------------------------------
  // Parentés
  // ---------------------------------------------------------------------------

  Future<List<Relation>> getRelations() => _read(
        'relations_$myId',
        () => _db.from('relations').select(),
        (json) => asJsonList(json).map(Relation.fromJson).toList(),
      );

  Future<void> setRelation(UserId relatedId, String relation) => _guard(() => relation.trim().isEmpty
      ? _db.from('relations').delete().eq('user_id', myId).eq('related_id', relatedId)
      : _db.from('relations').upsert({'user_id': myId, 'related_id': relatedId, 'relation': relation.trim()}));

  // ---------------------------------------------------------------------------
  // Assistant d'écriture (fonction serveur « plume »)
  // ---------------------------------------------------------------------------

  /// [mode] : « relances » (questions de suivi) ou « propre » (orthographe et ponctuation).
  Future<Json> assistant(String mode, {required String question, required String text}) async {
    final response = await _guard(() => _db.functions.invoke('plume', body: {'mode': mode, 'question': question, 'text': text}));
    final data = response.data;
    if (data is Map) return Map<String, dynamic>.from(data);
    throw ApiException.server('Réponse inattendue de l\'assistant');
  }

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

  Future<UserId> createManagedBook(int familyId, String firstname, String lastname) async {
    final id = await _guard(() => _db.rpc('create_managed_book',
        params: {'p_family_id': familyId, 'p_firstname': firstname, 'p_lastname': lastname}));
    return id.toString();
  }

  Future<void> deleteManagedBook(UserId userId) =>
      _guard(() => _db.rpc('delete_managed_book', params: {'p_user_id': userId}));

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
