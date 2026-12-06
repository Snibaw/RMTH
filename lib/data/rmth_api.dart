import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show VoidCallback, debugPrint;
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
      await Supabase.initialize(url: supabaseUrl, anonKey: supabaseKey);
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

  /// Adresse reliée au livre (vide tant que le lecteur n'en a pas donné).
  String get myEmail => _auth.currentUser?.email ?? '';

  /// Livre anonyme : perdu si l'app est désinstallée, tant qu'aucune adresse n'est reliée.
  bool get isAnonymous => _auth.currentUser?.isAnonymous ?? true;

  /// « Sauvegarder mon livre » : envoie un code à [email] pour la relier au livre actuel.
  Future<void> sendLinkCode(String email) => _guard(() => _auth.updateUser(UserAttributes(email: email.trim())));

  Future<String> confirmLinkCode(String email, String code) async {
    await _guard(() => _auth.verifyOTP(type: OtpType.emailChange, email: email.trim(), token: code.trim()));
    return 'Ton livre est sauvegardé : tu pourras le retrouver avec cette adresse.';
  }

  /// « Retrouver mon livre » : envoie un code à l'adresse d'un livre existant.
  Future<void> sendRecoveryCode(String email) =>
      _guard(() => _auth.signInWithOtp(email: email.trim(), shouldCreateUser: false));

  /// Remplace le livre de ce téléphone par celui relié à [email].
  Future<void> confirmRecoveryCode(String email, String code) async {
    await _guard(() => _auth.verifyOTP(type: OtpType.email, email: email.trim(), token: code.trim()));
    await clearCache();
  }

  // ---------------------------------------------------------------------------
  // Catalogue
  // ---------------------------------------------------------------------------

  Future<List<Category>> getCategories() => _read(
        'categories',
        () => _db.from('categories').select().order('position').order('id'),
        (json) => asJsonList(json).map(Category.fromJson).toList(),
      );

  Future<List<Question>> getQuestions() => _read(
        'questions',
        () => _db.from('questions').select().order('position').order('id'),
        (json) => asJsonList(json).map(Question.fromJson).toList(),
      );

  // ---------------------------------------------------------------------------
  // Lecteur
  // ---------------------------------------------------------------------------

  Future<Person> getMe() {
    final id = myId;
    return _read(
      'me_$id',
      () => _db.from('profiles').select().eq('id', id).single(),
      (json) => Person.fromJson(Map<String, dynamic>.from(json as Map), email: myEmail),
    );
  }

  Future<String?> updateMe(String firstname, String lastname) async {
    final id = myId;
    await _guard(() => _db.from('profiles').update({'firstname': firstname.trim(), 'lastname': lastname.trim()}).eq('id', id));
    return null;
  }

  // ---------------------------------------------------------------------------
  // Pages
  // ---------------------------------------------------------------------------

  /// Mes pages et celles de mes familles (le serveur filtre).
  Future<List<Answer>> getAnswers() => _read(
        'answers_$myId',
        () => _db.from('answers').select('id, user_id, question_id, text, updated_at'),
        (json) => asJsonList(json).map(Answer.fromJson).toList(),
      );

  /// Écrit ou remplace ma page pour [questionId].
  Future<String?> saveAnswer(int questionId, String text) async {
    final id = myId;
    await _guard(() => _db
        .from('answers')
        .upsert({'user_id': id, 'question_id': questionId, 'text': text}, onConflict: 'user_id,question_id'));
    return null;
  }

  Future<String?> deleteAnswer(int answerId) async {
    await _guard(() => _db.from('answers').delete().eq('id', answerId));
    return null;
  }

  /// Efface toutes mes pages, renvoie leur nombre.
  Future<int> deleteAllMyAnswers() async {
    final id = myId;
    final rows = await _guard(() => _db.from('answers').delete().eq('user_id', id).select('id'));
    return rows.length;
  }

  // ---------------------------------------------------------------------------
  // Familles
  // ---------------------------------------------------------------------------

  Future<List<Family>> getFamilies() => _read(
        'families_$myId',
        () => _db
            .from('families')
            .select('id, name, owner_id, created_at, family_members(joined_at, profiles(*))')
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
