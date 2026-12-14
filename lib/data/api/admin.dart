part of '../rmth_api.dart';

/// Configuration à distance, plantages et pages réservées à l'administrateur.
mixin _AdminApi on _ApiCore {
  // ---------------------------------------------------------------------------
  // Configuration à distance
  // ---------------------------------------------------------------------------

  Future<AppConfig> getConfig() => _read(
        'config',
        () => _db.from('app_config').select('key, value'),
        (json) => AppConfig.fromRows(asJsonList(json)),
      );

  /// Plantage remonté par l'app (jamais le contenu des pages). Ne lève jamais d'erreur.
  /// Certaines erreurs de la base recopient la ligne entière (« Failing row contains (…) »),
  /// donc le texte d'une page : on ne garde que le type d'erreur, jamais le contenu.
  static String _withoutUserText(String error) => error
      .replaceAll(RegExp(r'Failing row contains .*'), 'Failing row contains (…)')
      .replaceAllMapped(RegExp(r'(details|hint): .*?(?=, (?:code|hint|details):|\)$|$)', multiLine: true),
          (m) => '${m[1]}: …')
      .replaceAll(RegExp(r'Key \(.*?\)=\(.*?\)'), 'Key (…)=(…)')
      .replaceAll(RegExp(r'"[^"]{40,}"'), '"…"');

  /// [error] : seulement le type de l'erreur et la première ligne, nettoyée (voir main.dart).
  Future<void> sendCrash(String error, String stack, {required String appVersion, required String device}) async {
    if (!isSignedIn) return;
    String cut(String v, int n) => v.length > n ? v.substring(0, n) : v;
    try {
      await _db.from('crash_reports').insert({
        'error': cut(_withoutUserText(error), 2000),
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

  /// Le lecteur est-il administrateur ? Lève une erreur si le serveur n'a pas répondu
  /// (pour réessayer plutôt que de cacher l'onglet Administration jusqu'au prochain lancement).
  Future<bool> isAppAdmin() async => await _db.rpc('is_app_admin') == true;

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

  Future<void> sendFeedback(String message, {String title = '', required String appVersion, required String device}) =>
      _guard(() => _db.from('feedback').insert({
            'title': title.trim().length > 150 ? title.trim().substring(0, 150) : title.trim(),
            'message': message.trim(),
            'app_version': appVersion,
            'device': device,
          }));

  Future<List<FeedbackMessage>> adminFeedback() async {
    final rows = asJsonList(await _guard(() => _db.rpc('admin_feedback')));
    return rows.map(FeedbackMessage.fromJson).toList();
  }

  Future<void> deleteFeedback(int id) => _guard(() => _db.rpc('admin_delete_feedback', params: {'p_id': id}));

  Future<List<AccountUsage>> adminUsage() async {
    final rows = asJsonList(await _guard(() => _db.rpc('admin_usage')));
    return rows.map(AccountUsage.fromJson).toList();
  }

  // Anti-automatisation : comptes suspendus et alertes.

  Future<List<SecurityAlert>> adminAlerts() async {
    final rows = asJsonList(await _guard(() => _db.rpc('admin_alerts')));
    return rows.map(SecurityAlert.fromJson).toList();
  }

  Future<void> adminUnblock(UserId userId) => _guard(() => _db.rpc('admin_unblock', params: {'p_user_id': userId}));

  /// Alertes non traitées apparues depuis [since] (0 si on n'est pas administrateur).
  Future<int> adminNewAlerts(DateTime since) async =>
      asInt(await _guard(() => _db.rpc('admin_new_alerts', params: {'p_since': since.toUtc().toIso8601String()})), 0);

  // ---------------------------------------------------------------------------
  // Questions proposées et comptes bannis
  // ---------------------------------------------------------------------------

  Future<List<QuestionSuggestion>> adminSuggestions() async {
    final rows = await _guard(() => _db.rpc('admin_question_suggestions'));
    return asJsonList(rows).map(QuestionSuggestion.fromJson).toList();
  }

  /// Accepter (texte éventuellement corrigé) ou refuser une proposition ; refuser la retire de la file.
  Future<void> adminDecideSuggestion(int id, {required bool accept, String? text, String? textEn}) =>
      _guard(() => _db.rpc('admin_decide_suggestion', params: {
            'p_id': id,
            'p_accept': accept,
            if (text != null) 'p_text': text,
            if (textEn != null) 'p_text_en': textEn,
          }));

  /// Traduction automatique d'une question (service gratuit MyMemory), à relire par l'administrateur.
  /// [from] et [to] : « fr » ou « en ». Renvoie null si le service ne répond pas.
  Future<String?> translateText(String text, {required String from, required String to}) async {
    if (text.trim().isEmpty) return null;
    try {
      final uri = Uri.https('api.mymemory.translated.net', '/get', {'q': text.trim(), 'langpair': '$from|$to'});
      final response = await http.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return null;
      final json = jsonDecode(response.body);
      final data = json is Map ? json['responseData'] : null;
      final out = data is Map ? data['translatedText']?.toString().trim() : null;
      if (out == null || out.isEmpty || out.toUpperCase().contains('MYMEMORY WARNING')) return null;
      return out;
    } catch (e) {
      AppLog.info('Traduction automatique indisponible ($e)');
      return null;
    }
  }

  /// Bannir de toute l'app, par e-mail ou code lecteur.
  Future<String?> adminBan(String target) async {
    final result = await _guard(() => _db.rpc('admin_ban', params: {'p_target': target}));
    switch (result?.toString()) {
      case 'inconnu':
        throw ApiException.rejected(
            userMessage: target.contains('@') ? tr('Cette adresse e-mail n\'est pas valide.') : tr('Aucun lecteur avec ce code.'));
      case 'admin':
        throw ApiException.rejected(userMessage: tr('On ne peut pas bannir un administrateur.'));
      case 'deja':
        throw ApiException.rejected(userMessage: tr('Ce compte est déjà banni.'));
    }
    return tr('Compte banni : il n\'a plus accès à rien.');
  }

  Future<List<BannedAccount>> adminBanned() async {
    final rows = await _guard(() => _db.rpc('admin_banned'));
    return asJsonList(rows).map(BannedAccount.fromJson).toList();
  }

  Future<void> adminUnban(int id) => _guard(() => _db.rpc('admin_unban', params: {'p_id': id}));

  /// Top 10 des écrivains (de tous les temps, ou de la semaine en cours, heure de Paris).
  Future<List<LeaderboardEntry>> adminLeaderboard({required bool week}) async {
    final rows = await _guard(() => _db.rpc('admin_leaderboard', params: {'p_week': week}));
    return asJsonList(rows).map(LeaderboardEntry.fromJson).toList();
  }
}
