part of '../rmth_api.dart';

/// Place occupée par les photos et voix d'un livre.
class MediaSpace {
  const MediaSpace({required this.status, required this.used, required this.limit});
  final String status;
  final int used;
  final int limit;
  bool get ok => status == 'ok';
  static String mb(int bytes) => tr('{0} Mo', [(bytes / 1048576).round()]);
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
  const CrashReport(
      {required this.id, required this.error, this.stack = '', this.createdAt, this.appVersion = '', this.device = ''});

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

/// Une idée ou un souci envoyé depuis l'app (« Une idée, un souci ? »).
class FeedbackMessage {
  const FeedbackMessage({required this.id, required this.message, this.title = '', this.createdAt, this.appVersion = '', this.device = '', this.who = ''});

  factory FeedbackMessage.fromJson(Json json) => FeedbackMessage(
        id: asInt(json['id']),
        message: asString(json['message']),
        title: asString(json['title']),
        createdAt: asDate(json['created_at']),
        appVersion: asString(json['app_version']),
        device: asString(json['device']),
        who: asString(json['who']),
      );

  final int id;
  final String title;
  final String message;
  final DateTime? createdAt;
  final String appVersion;
  final String device;
  final String who;
}

/// Place occupée sur le serveur (offre gratuite : 1 Go) et compteurs de l'administrateur.
class AdminStats {
  const AdminStats({this.usedBytes = 0, this.files = 0, this.openReports = 0, this.crashesThisWeek = 0, this.dbBytes = 0});

  factory AdminStats.fromJson(Json json) => AdminStats(
        usedBytes: asInt(json['used_bytes'], 0),
        files: asInt(json['files'], 0),
        openReports: asInt(json['open_reports'], 0),
        crashesThisWeek: asInt(json['crashes_7d'], 0),
        dbBytes: asInt(json['db_bytes'], 0),
      );

  static const freeBytes = 1024 * 1048576;

  /// Base de données : 500 Mo sur l'offre gratuite.
  static const freeDbBytes = 500 * 1048576;

  final int dbBytes;

  final int usedBytes;
  final int files;
  final int openReports;
  final int crashesThisWeek;

  double get usedShare => usedBytes / freeBytes;
}

/// Compte qui a fait trop d'actions d'un coup (robot, script) : suspendu 24 heures.
class SecurityAlert {
  const SecurityAlert({
    required this.id,
    required this.userId,
    required this.who,
    required this.action,
    required this.hits,
    this.createdAt,
    this.handledAt,
    this.blockedUntil,
  });

  factory SecurityAlert.fromJson(Json json) => SecurityAlert(
        id: asInt(json['id']),
        userId: asString(json['user_id']),
        who: asString(json['who'], tr('Compte supprimé')),
        action: asString(json['action']),
        hits: asInt(json['hits'], 0),
        createdAt: asDate(json['created_at']),
        handledAt: asDate(json['handled_at']),
        blockedUntil: asDate(json['blocked_until']),
      );

  final int id;
  final UserId userId;
  final String who;
  final String action;
  final int hits;
  final DateTime? createdAt;
  final DateTime? handledAt;
  final DateTime? blockedUntil;

  /// Compte arrêté pour trop de photos et de voix envoyées en une journée.
  bool get isMediaQuota => action == 'media_quota' || action == 'media_day';

  bool get isBlocked => blockedUntil != null && blockedUntil!.isAfter(DateTime.now());

  String get actionLabel => switch (action) {
        'answers' => tr('pages enregistrées'),
        'comments' => tr('petits mots'),
        'reactions' => tr('réactions'),
        'join' => tr('codes de famille essayés'),
        'invite' => 'invitations',
        'media' => tr('photos ou voix'),
        'custom_questions' => tr('questions posées'),
        'family_code' => tr('codes de famille demandés'),
        'create_family' => tr('familles créées'),
        'media_quota' || 'media_day' => tr('Mo de photos et de voix'),
        'drafts' => 'brouillons',
        'family_preview' => tr('codes de famille regardés'),
        _ => action,
      };
}

/// Place occupée par les photos et voix d'un compte (vue de l'administrateur).
class AccountUsage {
  const AccountUsage({required this.userId, required this.who, required this.usedBytes, required this.files, required this.limitBytes});

  factory AccountUsage.fromJson(Json json) => AccountUsage(
        userId: asString(json['user_id']),
        who: asString(json['who'], tr('Sans nom')),
        usedBytes: asInt(json['used_bytes'], 0),
        files: asInt(json['files'], 0),
        limitBytes: asInt(json['limit_bytes'], 0),
      );

  final UserId userId;
  final String who;
  final int usedBytes;
  final int files;
  final int limitBytes;

  /// L'administrateur n'a pas de limite (1 To côté serveur).
  bool get unlimited => limitBytes >= 1024 * 1024 * 1048576;
}

/// Une question proposée par un lecteur (en attente, dans la file, ou publiée).
class QuestionSuggestion {
  const QuestionSuggestion({
    required this.id,
    required this.who,
    required this.text,
    this.textEn = '',
    this.lang = 'fr',
    required this.status,
    this.createdAt,
    this.queueRank,
  });

  factory QuestionSuggestion.fromJson(Json json) => QuestionSuggestion(
        id: asInt(json['id']),
        who: asString(json['who']),
        text: asString(json['text']),
        textEn: asString(json['text_en']),
        lang: asString(json['lang'], 'fr'),
        status: asString(json['status'], 'pending'),
        createdAt: asDate(json['created_at']),
        queueRank: json['queue_rank'] == null ? null : asInt(json['queue_rank']),
      );

  final int id;
  final String who;
  final String text;

  /// Version anglaise (vide tant qu'elle n'est pas faite).
  final String textEn;

  /// Langue dans laquelle le lecteur l'a proposée : « fr » ou « en ».
  final String lang;

  /// pending, accepted (dans la file), published.
  final String status;
  final DateTime? createdAt;

  /// Place dans la file (1 = la prochaine question de la semaine).
  final int? queueRank;
}

/// Un compte banni de toute l'app.
class BannedAccount {
  const BannedAccount({required this.id, required this.label, this.createdAt});

  factory BannedAccount.fromJson(Json json) =>
      BannedAccount(id: asInt(json['id']), label: asString(json['label']), createdAt: asDate(json['created_at']));

  final int id;
  final String label;
  final DateTime? createdAt;
}

/// Une ligne du classement de l'administrateur (nombre de réponses écrites).
class LeaderboardEntry {
  const LeaderboardEntry({required this.userId, required this.who, required this.answers});

  factory LeaderboardEntry.fromJson(Json json) => LeaderboardEntry(
        userId: asString(json['user_id']),
        who: asString(json['who'], tr('Sans nom')),
        answers: asInt(json['answers'], 0),
      );

  final UserId userId;
  final String who;
  final int answers;
}
