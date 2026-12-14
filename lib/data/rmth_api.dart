import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show VoidCallback, compute, kIsWeb;
import 'package:flutter/services.dart' show Uint8List;
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/api/api_exception.dart';
import '../core/limits.dart';
import '../core/services/google_nonce.dart';
import '../core/services/push.dart';
import '../core/utils/app_log.dart';
import '../core/utils/photo_privacy.dart';
import 'models/json.dart';
import 'models/models.dart';
import '../core/i18n/i18n.dart';

part 'api/account.dart';
part 'api/admin.dart';
part 'api/admin_models.dart';
part 'api/books.dart';
part 'api/catalog.dart';
part 'api/pages.dart';
part 'api/social.dart';
part 'api/families.dart';

/// Accès aux données du livre, hébergées sur Supabase (voir `supabase/` à la racine du dépôt).
///
/// Les droits sont vérifiés côté serveur (RLS) : l'app ne voit que ses pages et celles de ses familles.
/// Les lectures gardent leur dernière réponse sur le téléphone : sans réseau, on relit cette copie
/// (lecture hors ligne) et seules l'écriture et les invitations demandent une connexion.
/// Les méthodes d'action renvoient un message éventuel ; sinon l'écran affiche le sien.
class RmthApi extends _ApiCore with _AccountApi, _AdminApi, _CatalogApi, _PagesApi, _SocialApi, _FamilyApi, _BookApi {
  RmthApi(
    SupabaseClient db, {
    SharedPreferences? cache,
    VoidCallback? onNetworkError,
    VoidCallback? onOffline,
    VoidCallback? onOnline,
  }) : super(db, cache: cache, onNetworkError: onNetworkError, onOffline: onOffline, onOnline: onOnline);

  static const supabaseUrl = 'https://paqejdxlfjlnfszfxbem.supabase.co';
  /// Site web (Cloudflare Pages) : la même app, plus la politique de confidentialité.
  static const siteUrl = 'https://rmth.pages.dev';
  static const supabaseKey = 'sb_publishable_uCfI_MauhaXvgqo_9Pe1EA_3ZoGj_RK';

  /// À appeler une fois au démarrage (et dans la tâche de fond) avant tout accès.
  static Future<void> init() async {
    try {
      Supabase.instance.client;
    } catch (_) {
      await Supabase.initialize(url: supabaseUrl, anonKey: supabaseKey); // ignore: deprecated_member_use
    }
  }

  static const mediaBucket = 'media';
}

/// Socle commun : client Supabase, traduction des erreurs, copies locales et lecture par tranches.
/// Chaque domaine (compte, pages, familles…) est rangé dans son fichier sous `api/`.
abstract class _ApiCore {
  _ApiCore(this._db, {SharedPreferences? cache, this.onNetworkError, this.onOffline, this.onOnline}) : _cache = cache;

  final SupabaseClient _db;
  final SharedPreferences? _cache;
  final VoidCallback? onNetworkError;
  final VoidCallback? onOffline;
  final VoidCallback? onOnline;

  GoTrueClient get _auth => _db.auth;

  /// Identifiant du lecteur connecté.
  UserId get myId {
    final user = _auth.currentUser;
    if (user == null) throw ApiException.rejected(userMessage: tr('Tu n\'es pas connecté.'));
    return user.id;
  }

  /// Un livre est ouvert : compte Google, compte e-mail ou mode démo.
  bool get isSignedIn => _auth.currentUser != null;

  /// Mode démo (compte anonyme) : on écrit son livre, sans aucun échange avec les autres.
  bool get isDemo => _auth.currentUser?.isAnonymous ?? false;

  /// Adresse du compte (Google ou e-mail) relié au livre ; vide en mode démo.
  String get myEmail => _auth.currentUser?.email ?? '';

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
      // Compte banni : le serveur refuse toutes les requêtes, l'app ne montre plus que l'écran « accès suspendu ».
      if (e.toString().contains(bannedMarker)) accountBanned.value = true;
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
      if (e.message.contains(demoMarker)) return ApiException.rejected(userMessage: demoMessage, details: e.code);
      if (ours.contains(e.code)) return ApiException.rejected(userMessage: e.message, details: e.code);
      if (e.code == '42501' || e.message.contains('row-level security')) {
        return ApiException.rejected(userMessage: tr('Tu n\'as pas le droit de faire ça.'), details: e.message);
      }
      if (e.code == '23514') {
        return ApiException.rejected(userMessage: tr('Ce texte est vide ou trop long.'), details: e.message);
      }
      return ApiException.server('${e.code}: ${e.message}');
    }
    if (e is AuthException) {
      final code = e.code ?? '';
      final message = switch (code) {
        'otp_expired' => tr('Ce code n\'est pas le bon, ou il n\'est plus valable.'),
        'email_exists' ||
        'user_already_exists' =>
          tr('Cette adresse a déjà un livre : connecte-toi avec elle (ou avec Google).'),
        'invalid_credentials' => tr('Adresse ou mot de passe incorrect.'),
        'email_not_confirmed' => tr('Ton adresse n\'est pas encore confirmée : saisis le code reçu par e-mail.'),
        'weak_password' => tr('Ce mot de passe est trop simple : au moins 8 caractères.'),
        'same_password' => tr('C\'est déjà ton mot de passe actuel.'),
        'captcha_failed' => tr('La petite vérification anti-robot a échoué. Réessaie.'),
        'email_provider_disabled' => tr('La connexion par e-mail n\'est pas encore ouverte.'),
        'unexpected_failure' when e.message.contains('Database error') =>
          tr('Cette adresse e-mail n\'est pas acceptée (adresse jetable ?).'),
        'over_email_send_rate_limit' ||
        'over_request_rate_limit' =>
          tr('Trop de demandes d\'un coup. Réessaie dans quelques minutes.'),
        'otp_disabled' || 'user_not_found' => tr('Aucun livre n\'est relié à cette adresse.'),
        'email_address_invalid' || 'validation_failed' => tr('Cette adresse e-mail ne semble pas valide.'),
        'anonymous_provider_disabled' => tr('La connexion n\'est pas encore ouverte sur le serveur.'),
        'identity_already_exists' => tr('Ce compte Google est déjà relié à un autre livre.'),
        'provider_disabled' ||
        'validation_failed_provider' =>
          tr('La connexion Google n\'est pas encore activée sur le serveur.'),
        'manual_linking_disabled' => tr('La liaison de compte n\'est pas encore activée sur le serveur.'),
        _ => e.statusCode == '403' ? tr('Ce code n\'est pas le bon.') : tr('La connexion n\'a pas abouti.'),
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
      try {
        await cache?.setString(cacheKey, await _encode(json));
      } catch (e) {
        // Copie locale pleine (site web : le navigateur plafonne vers 5 Mo) : on s'en passe,
        // le livre reste lu depuis le serveur. L'ancienne copie, périmée, est retirée.
        AppLog.warn('Copie locale impossible ($key)', e);
        try {
          await cache?.remove(cacheKey);
        } catch (_) {}
      }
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

  static const _pageSize = Limits.pageSize;

  Future<List<Object?>> _allRows(PostgrestTransformBuilder<List<Map<String, dynamic>>> Function() query) async {
    final rows = <Object?>[];
    for (var from = 0;; from += _pageSize) {
      final chunk = await query().range(from, from + _pageSize - 1);
      rows.addAll(chunk);
      if (chunk.length < _pageSize) return rows;
    }
  }
}

Object? _jsonDecode(String text) => jsonDecode(text);
String _jsonEncode(Object? json) => jsonEncode(json);
