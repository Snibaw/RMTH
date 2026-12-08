import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../data/rmth_api.dart';
import 'book_feedback.dart';
import '../utils/app_log.dart';

/// Sons choisis dans le banc d'essai : rangés dans le bucket public « sounds » de Supabase,
/// téléchargés une fois sur le téléphone, puis joués à la place des sons livrés avec l'app.
/// Changer un son ne demande donc plus de nouvelle version de l'app.
abstract final class SoundBank {
  /// Emplacements réglables (dans l'ordre du banc d'essai) et leur nom à l'écran.
  static const slots = <BookSound, String>{
    BookSound.page: 'Page qui tourne',
    BookSound.papy: 'Voix du papy',
    BookSound.bookOpen: 'Livre qu\'on ouvre',
    BookSound.stamp: 'Tampon',
    BookSound.paper: 'Petit mot, réaction',
    BookSound.eraser: 'Gomme',
    BookSound.tear: 'Page arrachée',
    BookSound.wax: 'Capsule qui s\'ouvre',
    BookSound.envelope: 'Enveloppe',
    BookSound.chime: 'Clochette',
    BookSound.recOn: 'Début d\'enregistrement',
    BookSound.recOff: 'Fin d\'enregistrement',
  };

  static String publicUrl(String path) =>
      '${RmthApi.supabaseUrl}/storage/v1/object/public/sounds/${Uri.encodeFull(path)}';

  static String _lastApplied = '';

  /// Applique le choix gardé dans app_config.sounds (sans effet s'il n'a pas changé).
  static Future<void> apply(Map<String, dynamic> choice) async {
    final signature = choice.toString();
    if (signature == _lastApplied) return;
    _lastApplied = signature;
    BookFeedback.papyVoice = PapyVoice.fromName(choice['papy_mode']?.toString());
    final files = <BookSound, List<String>>{};
    try {
      final dir = Directory('${(await getApplicationSupportDirectory()).path}/sounds');
      for (final sound in slots.keys) {
        final paths = choice[sound.name];
        if (paths is! List || paths.isEmpty) continue;
        final local = <String>[];
        for (final p in paths) {
          final file = await _download(dir, p.toString());
          if (file != null) local.add(file);
        }
        if (local.isNotEmpty) files[sound] = local;
      }
    } catch (e) {
      AppLog.warn('Sons du banc d\'essai non chargés', e);
    }
    await BookFeedback.useRemote(files);
  }

  /// Télécharge un son une seule fois (le nom de fichier change quand le son change).
  static Future<String?> _download(Directory dir, String path) async {
    final file = File('${dir.path}/$path');
    if (await file.exists() && await file.length() > 0) return file.path;
    try {
      final response = await http.get(Uri.parse(publicUrl(path))).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) return null;
      await file.parent.create(recursive: true);
      await file.writeAsBytes(response.bodyBytes);
      return file.path;
    } catch (_) {
      return null;
    }
  }
}
