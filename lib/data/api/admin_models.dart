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
