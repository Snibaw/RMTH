import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:workmanager/workmanager.dart';

import '../../data/models/json.dart';
import '../../state/settings.dart';
import '../../data/rmth_api.dart';
import '../utils/app_log.dart';

/// Notifications locales :
/// - le rappel quotidien, une fois par jour à l'heure choisie, tant que le souvenir du jour n'est pas écrit ;
/// - « mes proches ont écrit » : une tâche de fond regarde de temps en temps si de nouvelles pages
///   de la famille sont arrivées. Le serveur réveille aussi le téléphone dès qu'il se passe quelque
///   chose (voir push.dart) : la même vérification tourne alors tout de suite.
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
      'souvenir_du_jour_clochette',
      'Rappel quotidien',
      channelDescription: 'Le petit rappel pour écrire la question de la semaine.',
      // La clochette du livre plutôt que le son du téléphone (nouveau canal : le son d'un canal
      // Android ne peut plus changer une fois créé).
      sound: RawResourceAndroidNotificationSound('chime'),
      // Petite icône : silhouette de l'arbre (Android n'en garde que la forme) ; grande icône :
      // le logo en couleurs, visible notification repliée comme dépliée.
      icon: 'ic_stat_rmth',
      largeIcon: DrawableResourceAndroidBitmap('notif_large'),
      color: Color(0xFFD38E68),
    ),
  );

  static const _alertsKey = 'admin_alerts_checked';
  static const _feedbackKey = 'admin_feedback_checked';
  static const _quotaKey = 'admin_quota_checked';

  static const _familyDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'pages_des_proches_clochette',
      'Pages de mes proches',
      channelDescription: 'Quand quelqu\'un de ta famille écrit une nouvelle page.',
      sound: RawResourceAndroidNotificationSound('chime'),
      // Petite icône : silhouette de l'arbre (Android n'en garde que la forme) ; grande icône :
      // le logo en couleurs, visible notification repliée comme dépliée.
      icon: 'ic_stat_rmth',
      largeIcon: DrawableResourceAndroidBitmap('notif_large'),
      color: Color(0xFFD38E68),
    ),
  );

  static Future<void> init() async {
    try {
      await _initPlugin(onTap: (route) => onOpen?.call(route));
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) launchRoute = launch!.notificationResponse?.payload;
      await Workmanager().initialize(familyWatcherDispatcher);
    } catch (e) {
      AppLog.warn('Notifications indisponibles', e);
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
      settings: const InitializationSettings(android: AndroidInitializationSettings('ic_stat_rmth')),
      onDidReceiveNotificationResponse: (response) {
        final route = response.payload;
        if (route != null && route.isNotEmpty) onTap?.call(route);
      },
    );
    _ready = true;
    // Anciens canaux (son du téléphone), remplacés par ceux à la clochette.
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    for (final old in const ['souvenir_du_jour', 'pages_des_proches']) {
      try {
        await android?.deleteNotificationChannel(channelId: old);
      } catch (_) {}
    }
  }

  static Future<bool> requestPermission() async {
    if (!_ready) return false;
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await android?.requestNotificationsPermission() ?? true;
  }

  /// Rappel quotidien : une notification par jour pour les prochains jours, à l'heure choisie.
  /// Une fois la question de la semaine écrite, plus de rappel jusqu'à la suivante ([nextWeek]).
  /// Reprogrammé à chaque ouverture et à chaque page écrite, donc on ne reçoit jamais de rappel inutile.
  static Future<void> scheduleDaily(
    AppSettings settings, {
    required bool todayWritten,
    String? question,
    DateTime? lastWritten,
    DateTime? nextWeek,
  }) async {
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
      if (todayWritten && (i == 0 || (nextWeek != null && at.isBefore(nextWeek)))) continue;
      final thisWeek = nextWeek == null || at.isBefore(nextWeek);
      await _plugin.zonedSchedule(
        id: _dailyBase + i,
        scheduledDate: at,
        notificationDetails: _dailyDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: thisWeek && !todayWritten ? 'La question de la semaine t\'attend' : 'Une nouvelle question t\'attend',
        body: (thisWeek && !todayWritten ? question : null) ??
            'La question de la semaine t\'attend sur ton post-it. Quelques lignes suffisent.',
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
          constraints: Constraints(networkType: NetworkType.connected, requiresBatteryNotLow: true),
          existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
        );
      } else {
        await Workmanager().cancelByUniqueName(_familyTask);
      }
    } catch (e) {
      AppLog.warn('Surveillance de la famille indisponible', e);
    }
  }

  /// Moment jusqu'où tout a été vu (dans l'app ou par une notification).
  static const lastCheckKey = 'notify_last_check';
  static const _weeklyKey = 'notify_weekly_sent';
  static const _birthdayKey = 'notify_birthdays_sent';

  /// L'app est ouverte : ce qui s'est passé jusqu'ici ne fera pas l'objet d'une notification.
  static Future<void> markAllSeen(SharedPreferences prefs) =>
      prefs.setString(lastCheckKey, DateTime.now().toUtc().toIso8601String());

  /// Ancienne mécanique (pages déjà connues) gardée pour compatibilité.
  static Future<void> rememberKnownAnswers(SharedPreferences prefs, Iterable<int> answerIds) => markAllSeen(prefs);

  /// Exécuté en arrière-plan : nouvelles pages, questions, réactions, petits mots, capsules,
  /// invitations ; résumé du lundi ; anniversaires des proches.
  /// [fromPush] : réveil envoyé par le serveur, il y a du nouveau. On prévient même si l'app
  /// vient d'être ouverte (mais toujours pas la nuit, sauf alertes de l'administrateur).
  static Future<void> checkFamilyPages({bool fromPush = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final settingsRaw = prefs.getString('settings');
    final settings = settingsRaw == null
        ? const AppSettings()
        : AppSettings.fromJson(jsonDecode(settingsRaw) as Map<String, dynamic>);
    if (!settings.wantsBackgroundChecks) return;
    // Économie de batterie et de requêtes : rien la nuit, et rien si l'app vient d'être
    // ouverte (elle a déjà tout rechargé, l'utilisateur a vu les nouvelles pages).
    final now = DateTime.now();
    final lastVisit = prefs.getInt('lastVisit');
    final quiet = now.hour >= 22 ||
        now.hour < 8 ||
        (!fromPush && lastVisit != null && now.millisecondsSinceEpoch - lastVisit < const Duration(minutes: 45).inMilliseconds);

    // La session Supabase gardée par l'app est relue au démarrage du client.
    await RmthApi.init();
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return;
    if (!_ready) await _initPlugin();

    // Administrateur : alerte de sécurité (compte suspendu pour trop d'actions d'un coup),
    // même la nuit. Pour les autres lecteurs, le serveur répond toujours 0.
    try {
      final since = DateTime.tryParse(prefs.getString(_alertsKey) ?? '') ?? now.subtract(const Duration(hours: 2));
      final alerts = (await db.rpc('admin_new_alerts', params: {'p_since': since.toUtc().toIso8601String()})) as int? ?? 0;
      await prefs.setString(_alertsKey, now.toIso8601String());
      if (alerts > 0) {
        await _plugin.show(
          id: 9100,
          title: 'Alerte de sécurité',
          body: alerts == 1
              ? 'Un compte a été suspendu. À voir dans Signalements.'
              : '$alerts comptes suspendus. À voir dans Signalements.',
          notificationDetails: _familyDetails,
          payload: '/signalements',
        );
      }
    } catch (e) {
      AppLog.warn('Alertes de sécurité', e);
    }
    // Administrateur : idées et soucis envoyés depuis l'app.
    try {
      final since = DateTime.tryParse(prefs.getString(_feedbackKey) ?? '') ?? now.subtract(const Duration(hours: 2));
      final count = (await db.rpc('admin_new_feedback', params: {'p_since': since.toUtc().toIso8601String()})) as int? ?? 0;
      await prefs.setString(_feedbackKey, now.toIso8601String());
      if (count > 0) {
        await _plugin.show(
          id: 9101,
          title: count == 1 ? 'Une idée ou un souci' : '$count idées ou soucis',
          body: 'Un message est arrivé depuis l\'app. À lire dans Signalements.',
          notificationDetails: _familyDetails,
          payload: '/signalements',
        );
      }
    } catch (e) {
      AppLog.warn('Idées et soucis', e);
    }
    // Administrateur : comptes arrivés à leur limite de photos et voix.
    try {
      final since = DateTime.tryParse(prefs.getString(_quotaKey) ?? '') ?? now.subtract(const Duration(hours: 2));
      final rows = asJsonList(await db.rpc('admin_new_quota_hits', params: {'p_since': since.toUtc().toIso8601String()}));
      await prefs.setString(_quotaKey, now.toIso8601String());
      if (rows.isNotEmpty) {
        final names = rows.map((r) => asString(r['who'])).toSet().toList();
        await _plugin.show(
          id: 9102,
          title: 'Limite atteinte',
          body: names.length == 1
              ? '${names.first} a atteint sa limite de photos et voix. À voir dans Signalements.'
              : '${names.length} comptes ont atteint leur limite de photos et voix. À voir dans Signalements.',
          notificationDetails: _familyDetails,
          payload: '/signalements',
        );
      }
    } catch (e) {
      AppLog.warn('Limites atteintes', e);
    }
    if (quiet) return;

    // Noms des proches et intitulés des questions, depuis les copies gardées par l'app.
    final names = <String, String>{};
    final birthdays = <String, DateTime>{};
    final families = prefs.getString('cache_families_$userId');
    if (families != null) {
      for (final family in asJsonList(jsonDecode(families))) {
        for (final m in asJsonList(family['family_members'])) {
          final p = m['profiles'];
          if (p is! Map) continue;
          final id = asString(p['id']);
          final name = '${asString(p['firstname'])} ${asString(p['lastname'])}'.trim();
          if (name.isNotEmpty) names[id] = name;
          final birthday = asDate(p['birthday']);
          if (birthday != null && id != userId) birthdays[id] = birthday;
        }
      }
    }
    final titles = <int, String>{};
    final questions = prefs.getString('cache_questions');
    if (questions != null) {
      for (final q in asJsonList(jsonDecode(questions))) {
        titles[asInt(q['id'])] = asString(q['full_title'], asString(q['short_title']));
      }
    }
    String who(String id) => names[id] ?? 'Un de tes proches';

    if (settings.familyNotify) {
      final since = DateTime.tryParse(prefs.getString(lastCheckKey) ?? '');
      await markAllSeen(prefs);
      // Première fois : on retient seulement le moment présent.
      if (since != null) {
        final events = asJsonList(await db.rpc('my_activity', params: {'p_since': since.toUtc().toIso8601String(), 'p_limit': 50}));
        await _notifyEvents(events, who, titles);
      }
      await _notifyBirthdays(prefs, birthdays, who, now);
    }
    if (settings.weeklySummary && now.weekday == DateTime.monday && now.hour >= 9) {
      final week = '${now.year}-${now.month}-${now.day}';
      if (prefs.getString(_weeklyKey) != week) {
        await prefs.setString(_weeklyKey, week);
        final events = asJsonList(await db.rpc('my_activity', params: {
          'p_since': now.subtract(const Duration(days: 7)).toUtc().toIso8601String(),
          'p_limit': 500,
        }));
        final pages = events.where((e) => e['kind'] == 'page').length;
        final asked = events.where((e) => e['kind'] == 'question').length;
        final social = events.where((e) => const {'reaction', 'comment', 'version'}.contains(e['kind'])).length;
        if (pages + asked + social > 0) {
          final parts = [
            if (pages > 0) pages == 1 ? '1 nouvelle page' : '$pages nouvelles pages',
            if (asked > 0) asked == 1 ? '1 question pour la famille' : '$asked questions pour la famille',
            if (social > 0) social == 1 ? '1 réaction à tes pages' : '$social réactions et petits mots',
          ];
          await _plugin.show(
            id: _familyBase + 5,
            title: 'Ta semaine en famille',
            body: '${_names(parts)}.',
            notificationDetails: _familyDetails,
            payload: '/familles/activite',
          );
        }
      }
    }
  }

  static Future<void> _notifyEvents(List<Json> events, String Function(String) who, Map<int, String> titles) async {
    if (events.isEmpty) return;
    String? questionRoute(Json e) {
      final q = e['question_id'] ?? (e['custom_question_id'] == null ? null : -asInt(e['custom_question_id']));
      return q == null ? null : '/familles/question/$q';
    }

    // Une notification par sorte d'évènement, pour ne pas inonder le téléphone.
    final byKind = <String, List<Json>>{};
    for (final e in events) {
      (byKind[asString(e['kind'])] ??= []).add(e);
    }
    var slot = 0;
    Future<void> show(String title, String body, String route) => _plugin.show(
          id: _familyBase + 10 + slot++,
          title: title,
          body: body,
          notificationDetails: _familyDetails,
          payload: route,
        );

    final pages = byKind['page'] ?? const [];
    if (pages.length == 1) {
      final a = pages.single;
      final title = titles[asInt(a['question_id'])] ?? asString(a['detail']);
      await show('${who(asString(a['actor_id']))} a écrit une nouvelle page',
          title.isEmpty ? 'Viens la lire dans ton livre.' : title, questionRoute(a) ?? '/familles');
    } else if (pages.length > 1) {
      final writers = pages.map((a) => who(asString(a['actor_id']))).toSet().toList();
      await show('${pages.length} nouvelles pages dans ta famille', 'Écrites par ${_names(writers)}.', '/familles/activite');
    }
    for (final e in byKind['question'] ?? const <Json>[]) {
      await show('${who(asString(e['actor_id']))} pose une question à la famille', asString(e['detail']), questionRoute(e) ?? '/accueil');
    }
    for (final e in byKind['answered'] ?? const <Json>[]) {
      await show('${who(asString(e['actor_id']))} a répondu à ta question', asString(e['detail']), questionRoute(e) ?? '/familles');
    }
    final social = [...?byKind['reaction'], ...?byKind['comment'], ...?byKind['version']];
    if (social.length == 1) {
      final e = social.single;
      final name = who(asString(e['actor_id']));
      final text = switch (asString(e['kind'])) {
        'reaction' => '$name a réagi à ta page',
        'version' => '$name a raconté sa version de ton souvenir',
        _ => '$name t\'a laissé un petit mot',
      };
      await show(text, asString(e['kind']) == 'reaction' ? 'Viens voir.' : asString(e['detail']),
          questionRoute(e) ?? '/familles/activite');
    } else if (social.length > 1) {
      await show('Tes pages font réagir', '${social.length} réactions et petits mots t\'attendent.', '/familles/activite');
    }
    for (final e in byKind['mention'] ?? const <Json>[]) {
      await show('${who(asString(e['actor_id']))} parle de toi dans une page', 'Viens lire ce qu\'on raconte sur toi.',
          questionRoute(e) ?? '/familles/activite');
    }
    for (final e in byKind['capsule'] ?? const <Json>[]) {
      await show('Une capsule vient de s\'ouvrir', '${who(asString(e['actor_id']))} l\'avait scellée pour aujourd\'hui.',
          questionRoute(e) ?? '/familles/activite');
    }
    for (final e in byKind['join'] ?? const <Json>[]) {
      final family = asString(e['detail']);
      await show('${who(asString(e['actor_id']))} a rejoint ${family.isEmpty ? 'ta famille' : '« $family »'}',
          'Si tu ne connais pas cette personne, préviens l\'administrateur de la famille.', '/familles');
    }
    for (final e in byKind['invitation'] ?? const <Json>[]) {
      await show('${who(asString(e['actor_id']))} t\'invite dans une famille', 'Accepte l\'invitation pour lire leur livre.', '/familles');
    }
  }

  static Future<void> _notifyBirthdays(
    SharedPreferences prefs,
    Map<String, DateTime> birthdays,
    String Function(String) who,
    DateTime now,
  ) async {
    if (birthdays.isEmpty) return;
    final sent = {...?prefs.getStringList(_birthdayKey)};
    final today = DateTime(now.year, now.month, now.day);
    for (final entry in birthdays.entries) {
      final b = entry.value;
      final date = DateTime(today.year, b.month, b.day);
      final left = date.difference(today).inDays;
      if (left != 0 && left != 1) continue;
      final key = '${entry.key}:${today.year}:$left';
      if (sent.contains(key)) continue;
      sent.add(key);
      await _plugin.show(
        id: _familyBase + 40 + (entry.key.hashCode % 50).abs(),
        title: left == 0 ? 'C\'est l\'anniversaire de ${who(entry.key)} !' : 'Demain, c\'est l\'anniversaire de ${who(entry.key)}',
        body: 'Pourquoi ne pas lui écrire un petit mot, ou raconter un souvenir avec elle ou lui ?',
        notificationDetails: _familyDetails,
        payload: '/familles/lecteur/${entry.key}',
      );
    }
    await prefs.setStringList(_birthdayKey, sent.toList());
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
      AppLog.warn('Pages des proches', e);
    }
    return true;
  });
}
