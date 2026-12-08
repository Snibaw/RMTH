part of '../rmth_api.dart';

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
