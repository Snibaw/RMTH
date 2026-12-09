import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:package_info_plus/package_info_plus.dart';

/// Version de l'app, lue une seule fois au démarrage depuis pubspec.yaml (via le paquet Android) :
/// un seul numéro à tenir à jour.
String appVersion = '';

/// Modèle de système, pour les messages à l'équipe et les rapports de plantage.
String get deviceLabel => kIsWeb ? 'web' : '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';

Future<void> loadAppInfo() async {
  try {
    final info = await PackageInfo.fromPlatform();
    appVersion = info.version;
  } catch (_) {
    appVersion = '?';
  }
}
