import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../state/settings.dart';

/// Rappel quotidien et relance du soir, en notifications locales (comme NotificationUtils de la V1).
/// Toucher une notification ouvre directement la bonne page (lien direct dans le `payload`).
abstract final class Reminders {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  /// Page à ouvrir si l'app a été lancée par une notification.
  static String? launchRoute;

  /// Appelé quand on touche une notification alors que l'app tourne.
  static void Function(String route)? onOpen;

  static const _dailyBase = 100;
  static const _eveningId = 200;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'souvenir_du_jour',
      'Souvenir du jour',
      channelDescription: 'Le petit rappel pour écrire une page de ton livre.',
    ),
  );

  static Future<void> init() async {
    try {
      tzdata.initializeTimeZones();
      try {
        final info = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(info.identifier));
      } catch (_) {
        tz.setLocalLocation(tz.getLocation('Europe/Paris'));
      }
      await _plugin.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
        onDidReceiveNotificationResponse: (response) {
          final route = response.payload;
          if (route != null && route.isNotEmpty) onOpen?.call(route);
        },
      );
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) launchRoute = launch!.notificationResponse?.payload;
      _ready = true;
    } catch (e) {
      debugPrint('Notifications indisponibles : $e');
    }
  }

  static Future<bool> requestPermission() async {
    if (!_ready) return false;
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await android?.requestNotificationsPermission() ?? true;
  }

  /// Programme (ou annule) le rappel des jours choisis, à l'heure choisie.
  static Future<void> applySettings(AppSettings settings) async {
    if (!_ready) return;
    for (var day = 1; day <= 7; day++) {
      await _plugin.cancel(id: _dailyBase + day);
    }
    if (!settings.reminderEnabled) return;
    for (final day in settings.reminderDays) {
      await _plugin.zonedSchedule(
        id: _dailyBase + day,
        scheduledDate: _next(day, settings.reminderHour, settings.reminderMinute),
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: 'Une page t\'attend',
        body: 'Ton souvenir du jour est prêt. Quelques lignes suffisent.',
        payload: '/accueil',
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );
    }
  }

  /// Relance douce à 20 h si le souvenir du jour n'est pas encore écrit.
  static Future<void> scheduleEveningNudge({required bool enabled, int? questionId, String? question}) async {
    if (!_ready) return;
    await _plugin.cancel(id: _eveningId);
    if (!enabled || questionId == null) return;
    final now = tz.TZDateTime.now(tz.local);
    final at = tz.TZDateTime(tz.local, now.year, now.month, now.day, 20);
    if (!at.isAfter(now)) return;
    await _plugin.zonedSchedule(
      id: _eveningId,
      scheduledDate: at,
      notificationDetails: _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      title: 'Avant de fermer le livre…',
      body: question ?? 'Ton souvenir du jour n\'est pas encore écrit.',
      payload: '/ecrire/$questionId',
    );
  }

  static tz.TZDateTime _next(int weekday, int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var at = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    while (at.weekday != weekday || !at.isAfter(now)) {
      at = at.add(const Duration(days: 1));
    }
    return at;
  }
}
