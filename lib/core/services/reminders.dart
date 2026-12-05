import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:workmanager/workmanager.dart';

import '../../data/models/json.dart';
import '../../state/settings.dart';
import '../api/api_client.dart';

/// Notifications locales :
/// - le rappel quotidien, une fois par jour à l'heure choisie, tant que le souvenir du jour n'est pas écrit ;
/// - « mes proches ont écrit » : une tâche de fond regarde de temps en temps si de nouvelles pages
///   de la famille sont arrivées (il n'y a pas d'envoi de notifications côté serveur).
/// Toucher une notification ouvre directement la bonne page (lien direct dans le `payload`).
abstract final class Reminders {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  /// Page à ouvrir si l'app a été lancée par une notification.
  static String? launchRoute;

  /// Appelé quand on touche une notification alors que l'app tourne.
  static void Function(String route)? onOpen;

  static const _dailyBase = 100;
  static const _daysAhead = 7;
  static const _familyBase = 300;
  static const _familyTask = 'pages-des-proches';

  /// Pages déjà connues (identifiants), pour ne prévenir que des nouvelles.
  static const knownAnswersKey = 'notify_known_answers';

  static const _dailyDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'souvenir_du_jour',
      'Rappel quotidien',
      channelDescription: 'Le petit rappel pour écrire le souvenir du jour.',
    ),
  );

  static const _familyDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'pages_des_proches',
      'Pages de mes proches',
      channelDescription: 'Quand quelqu\'un de ta famille écrit une nouvelle page.',
    ),
  );

  static Future<void> init() async {
    try {
      await _initPlugin(onTap: (route) => onOpen?.call(route));
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) launchRoute = launch!.notificationResponse?.payload;
      await Workmanager().initialize(familyWatcherDispatcher);
    } catch (e) {
      debugPrint('Notifications indisponibles : $e');
    }
  }

  static Future<void> _initPlugin({void Function(String route)? onTap}) async {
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
        if (route != null && route.isNotEmpty) onTap?.call(route);
      },
    );
    _ready = true;
  }

  static Future<bool> requestPermission() async {
    if (!_ready) return false;
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await android?.requestNotificationsPermission() ?? true;
  }

  /// Rappel quotidien : une notification par jour pour les prochains jours, à l'heure choisie.
  /// Celle d'aujourd'hui est sautée si le souvenir du jour est déjà écrit. Reprogrammé à chaque
  /// ouverture et à chaque page écrite, donc on ne reçoit jamais de rappel inutile.
  static Future<void> scheduleDaily(AppSettings settings, {required bool todayWritten, String? question}) async {
    if (!_ready) return;
    for (var i = 0; i < _daysAhead; i++) {
      await _plugin.cancel(id: _dailyBase + i);
    }
    if (!settings.reminderEnabled) return;
    final now = tz.TZDateTime.now(tz.local);
    for (var i = 0; i < _daysAhead; i++) {
      final day = now.add(Duration(days: i));
      final at = tz.TZDateTime(tz.local, day.year, day.month, day.day, settings.reminderHour, settings.reminderMinute);
      if (!at.isAfter(now)) continue;
      if (i == 0 && todayWritten) continue;
      await _plugin.zonedSchedule(
        id: _dailyBase + i,
        scheduledDate: at,
        notificationDetails: _dailyDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: 'Ton souvenir du jour t\'attend',
        body: (i == 0 ? question : null) ?? 'Une petite question t\'attend sur ton post-it. Quelques lignes suffisent.',
        payload: '/accueil',
      );
    }
  }

  /// Active ou coupe la surveillance des pages de la famille.
  static Future<void> watchFamily(bool enabled) async {
    try {
      if (enabled) {
        await Workmanager().registerPeriodicTask(
          _familyTask,
          _familyTask,
          frequency: const Duration(hours: 1),
          constraints: Constraints(networkType: NetworkType.connected),
          existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
        );
      } else {
        await Workmanager().cancelByUniqueName(_familyTask);
      }
    } catch (e) {
      debugPrint('Surveillance de la famille indisponible : $e');
    }
  }

  /// Retient les pages déjà vues dans l'app : la tâche de fond ne préviendra que des suivantes.
  static Future<void> rememberKnownAnswers(SharedPreferences prefs, Iterable<int> answerIds) async {
    final known = {...?prefs.getStringList(knownAnswersKey), ...answerIds.map((e) => '$e')};
    await prefs.setStringList(knownAnswersKey, known.toList());
  }

  /// Exécuté en arrière-plan : récupère les pages, et prévient pour celles des proches arrivées depuis.
  static Future<void> checkFamilyPages() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getInt('userId');
    if (userId == null) return;
    final settingsRaw = prefs.getString('settings');
    if (settingsRaw != null) {
      final settings = AppSettings.fromJson(jsonDecode(settingsRaw) as Map<String, dynamic>);
      if (!settings.familyNotify) return;
    }

    final client = ApiClient();
    final answers = asJsonList((await client.get('answers', body: {'userId': userId}, silent: true)).json['data']);
    final known = prefs.getStringList(knownAnswersKey);
    final ids = <int>[];
    final fresh = <Json>[];
    for (final a in answers) {
      final id = asInt(a['id']);
      ids.add(id);
      if (known != null && !known.contains('$id') && asInt(a['userId']) != userId) fresh.add(a);
    }
    await rememberKnownAnswers(prefs, ids);
    // Première fois : on retient seulement ce qui existe déjà.
    if (known == null || fresh.isEmpty) return;

    // Noms des proches et intitulés des questions, depuis les copies gardées par l'app.
    final names = <int, String>{};
    final circles = prefs.getString('cache_circles_$userId');
    if (circles != null) {
      for (final family in asJsonList((jsonDecode(circles) as Map)['data'])) {
        for (final m in asJsonList(family['members'])) {
          final name = '${asString(m['firstname'])} ${asString(m['lastname'])}'.trim();
          if (name.isNotEmpty) names[asInt(m['id'])] = name;
        }
      }
    }
    final titles = <int, String>{};
    final questions = prefs.getString('cache_questions');
    if (questions != null) {
      for (final q in asJsonList((jsonDecode(questions) as Map)['data'])) {
        titles[asInt(q['id'])] = asString(q['fullTitle'], asString(q['shortTitle']));
      }
    }

    if (!_ready) await _initPlugin();
    if (fresh.length == 1) {
      final a = fresh.single;
      final who = names[asInt(a['userId'])] ?? 'Un de tes proches';
      final title = titles[asInt(a['questionId'])];
      await _plugin.show(
        id: _familyBase,
        title: '$who a écrit une nouvelle page',
        body: title == null || title.isEmpty ? 'Viens la lire dans ton livre.' : title,
        notificationDetails: _familyDetails,
        payload: '/familles/question/${asInt(a['questionId'])}',
      );
    } else {
      final writers = fresh.map((a) => names[asInt(a['userId'])]).whereType<String>().toSet().toList();
      await _plugin.show(
        id: _familyBase,
        title: '${fresh.length} nouvelles pages dans ta famille',
        body: writers.isEmpty ? 'Tes proches ont écrit. Viens les lire.' : 'Écrites par ${_names(writers)}.',
        notificationDetails: _familyDetails,
        payload: '/familles',
      );
    }
  }

  static String _names(List<String> names) {
    if (names.length == 1) return names.single;
    return '${names.sublist(0, names.length - 1).join(', ')} et ${names.last}';
  }
}

/// Point d'entrée de la tâche de fond (Android WorkManager).
@pragma('vm:entry-point')
void familyWatcherDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      await Reminders.checkFamilyPages();
    } catch (e) {
      debugPrint('Pages des proches : $e');
    }
    return true;
  });
}
