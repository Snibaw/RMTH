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
    final type =
        switch (ext) { 'mp3' => 'audio/mpeg', 'ogg' => 'audio/ogg', 'm4a' || 'aac' => 'audio/mp4', _ => 'audio/wav' };
    await _guard(
        () => _db.storage.from('sounds').uploadBinary(path, bytes, fileOptions: FileOptions(contentType: type)));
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

  Future<void> sendFeedback(String message, {required String appVersion, required String device}) => _guard(
      () => _db.from('feedback').insert({'message': message.trim(), 'app_version': appVersion, 'device': device}));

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
}
