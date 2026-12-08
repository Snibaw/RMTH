import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:ota_update/ota_update.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models/models.dart';
import '../../ui/widgets/book_dialogs.dart';
import '../app_info.dart';

/// Mise à jour proposée dans l'app : la GitHub Action dépose chaque APK dans Supabase et note son
/// numéro de build dans app_config.latest_app. Si ce numéro dépasse celui de l'app, on propose
/// de l'installer : téléchargement, puis installeur d'Android (la première fois, Android demande
/// d'autoriser l'installation depuis cette app). Utile aux proches qui n'ont pas Obtainium.
abstract final class AppUpdater {
  static const _declinedKey = 'update_declined_build';
  static bool _asked = false;
  static bool _running = false;

  static Future<void> offer(BuildContext context, AppConfig config, SharedPreferences prefs) async {
    if (_asked || _running || config.latestUrl.isEmpty || appBuild <= 0) return;
    if (config.latestBuild <= appBuild) return;
    // « Plus tard » : on ne redemande qu'à la build suivante.
    if (prefs.getInt(_declinedKey) == config.latestBuild) return;
    _asked = true;
    final yes = await showBookConfirm(
      context,
      title: 'Une nouvelle version t\'attend',
      message: 'La version ${config.latestVersion} (build ${config.latestBuild}) est prête. '
          'L\'installer maintenant ? Ton livre ne bouge pas.',
      confirmLabel: 'Installer',
    );
    if (!yes) {
      await prefs.setInt(_declinedKey, config.latestBuild);
      return;
    }
    install(config.latestUrl);
  }

  static void install(String url) {
    if (_running) return;
    _running = true;
    showBookToast('Téléchargement de la nouvelle version…');
    try {
      OtaUpdate().execute(url, destinationFilename: 'raconte-moi-ton-histoire.apk').listen(
        (event) {
          switch (event.status) {
            case OtaStatus.DOWNLOADING:
              break;
            case OtaStatus.INSTALLING:
            case OtaStatus.INSTALLATION_DONE:
              _running = false;
            case OtaStatus.PERMISSION_NOT_GRANTED_ERROR:
              _running = false;
              showBookToast('Autorise l\'installation depuis cette app, puis réessaie.', error: true);
            default:
              _running = false;
              debugPrint('Mise à jour : ${event.status} ${event.value}');
              showBookToast('La mise à jour n\'a pas pu se télécharger. Réessaie plus tard.', error: true);
          }
        },
        onError: (Object e) {
          _running = false;
          showBookToast('La mise à jour n\'a pas pu se télécharger. Réessaie plus tard.', error: true);
        },
      );
    } catch (e) {
      _running = false;
      showBookToast('La mise à jour n\'a pas pu se lancer.', error: true);
    }
  }
}
