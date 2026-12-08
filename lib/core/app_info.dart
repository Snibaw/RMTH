import 'dart:io';

import 'package:package_info_plus/package_info_plus.dart';

/// Version de l'app, lue une seule fois au démarrage depuis pubspec.yaml (via le paquet Android) :
/// un seul numéro à tenir à jour.
String appVersion = '';

/// Numéro de build (celui de la GitHub Action), pour la mise à jour proposée dans l'app.
int appBuild = 0;

/// Modèle de système, pour les messages à l'équipe et les rapports de plantage.
String get deviceLabel => '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';

Future<void> loadAppInfo() async {
  try {
    final info = await PackageInfo.fromPlatform();
    appVersion = info.version;
    appBuild = int.tryParse(info.buildNumber) ?? 0;
  } catch (_) {
    appVersion = '?';
  }
}
