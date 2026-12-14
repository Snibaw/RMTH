import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/api/api_exception.dart';
import 'core/router/app_router.dart';
import 'core/router/keys.dart';
import 'core/services/push.dart';
import 'core/services/reminders.dart';
import 'core/theme/book_theme.dart';
import 'state/daily.dart';
import 'state/local_store.dart';
import 'state/providers.dart';
import 'state/settings.dart';
import 'ui/screens/suspended_screen.dart';
import 'ui/widgets/ambiance.dart';
import 'ui/widgets/book_dialogs.dart';
import 'ui/widgets/launch_cover.dart';
import 'data/models/models.dart';
import 'core/app_info.dart';
import 'state/outbox.dart';
import 'core/i18n/i18n.dart';

class RmthApp extends ConsumerStatefulWidget {
  const RmthApp({super.key});

  @override
  ConsumerState<RmthApp> createState() => _RmthAppState();
}

class _RmthAppState extends ConsumerState<RmthApp> with WidgetsBindingObserver {
  /// Au retour dans l'app après ce délai, les données sont rechargées.
  static const _refreshAfter = Duration(minutes: 3);

  /// App ouverte à l'écran : les nouveautés (pages, post-it, invitations) arrivent toutes les 5 minutes.
  static const _refreshEvery = Duration(minutes: 5);
  Timer? _refreshTimer;
  bool _inForeground = true;

  bool _offlineDialogOpen = false;
  DateTime? _pausedAt;
  late bool _showCover;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshTimer = Timer.periodic(_refreshEvery, (_) {
      if (!_inForeground || ref.read(offlineProvider) || !ref.read(apiProvider).isSignedIn) return;
      refreshBook(ref);
    });
    final store = ref.read(localStoreProvider);
    // La couverture s'ouvre à chaque lancement (sauf si l'on arrive par une notification), et
    // seulement pour un compte connecté : sinon on arrive sur la page de connexion, pas sur le livre.
    _showCover = store.onboardingDone && ref.read(apiProvider).isSignedIn && Reminders.launchRoute == null;
    final settings = ref.read(settingsProvider);
    Reminders.watchFamily(settings.wantsBackgroundChecks);
    ref.read(apiProvider).touchMe();
    Push.register();
    // Pages écrites sans réseau lors d'une séance précédente : elles partent dès que possible.
    WidgetsBinding.instance.addPostFrameCallback((_) => _flushOutbox());
    if (store.onboardingDone && settings.reminderEnabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) => Reminders.requestPermission());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _inForeground = state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
    switch (state) {
      case AppLifecycleState.paused:
        _pausedAt = DateTime.now();
        ref.read(localStoreProvider).touchVisit();
      case AppLifecycleState.resumed:
        final pausedAt = _pausedAt;
        _pausedAt = null;
        // Plusieurs appareils : au retour, on recharge pour voir ce qui a été écrit ailleurs.
        _flushOutbox();
        if (pausedAt != null && DateTime.now().difference(pausedAt) >= _refreshAfter) {
          refreshBook(ref);
          ref.read(apiProvider).touchMe();
        }
      default:
        break;
    }
  }

  Future<void> _flushOutbox() async {
    final sent = await ref.read(outboxProvider).flush();
    if (sent > 0) showBookToast(sent == 1 ? tr('Ta page en attente est partie dans le livre.') : tr('{0} pages en attente sont parties dans le livre.', [sent]));
  }

  DateTime? _lastWritten() {
    final library = ref.read(libraryProvider).valueOrNull;
    if (library == null) return null;
    DateTime? last;
    for (final a in library.answersBy(library.me.id)) {
      final d = a.lastUpdated;
      if (d != null && (last == null || d.isAfter(last))) last = d;
    }
    return last;
  }

  bool _updateAsked = false;

  /// Version trop ancienne pour le serveur : on demande de mettre l'app à jour.
  Future<void> _checkMinVersion(AppConfig config) async {
    if (_updateAsked || !_isOlder(appVersion, config.minVersion)) return;
    _updateAsked = true;
    final context = rootNavigatorKey.currentContext;
    if (context == null) return;
    await showBookConfirm(
      context,
      title: tr('Une mise à jour t\'attend'),
      message: tr('Cette version de l\'app est trop ancienne pour la bibliothèque. Demande la nouvelle version à la personne qui t\'a donné l\'app, puis installe-la pour continuer à écrire.'),
      confirmLabel: tr('Compris'),
    );
  }

  static bool _isOlder(String current, String minimum) {
    List<int> parse(String v) => [for (final p in v.split('.')) int.tryParse(p) ?? 0];
    final a = parse(current), b = parse(minimum);
    for (var i = 0; i < 3; i++) {
      final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
      if (x != y) return x < y;
    }
    return false;
  }

  Future<void> _showOfflineDialog() async {
    if (_offlineDialogOpen) return;
    final context = rootNavigatorKey.currentContext;
    if (context == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showOfflineDialog());
      return;
    }
    _offlineDialogOpen = true;
    final retry = await showOfflineDialog(context);
    _offlineDialogOpen = false;
    if (retry && mounted) retryEverything(ref);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(networkErrorProvider, (previous, next) => _showOfflineDialog());
    // Rappel quotidien : reprogrammé à chaque fois que le souvenir du jour change (ou est écrit).
    ref.listen(dailyPickProvider, (previous, next) {
      final pick = next.valueOrNull;
      if (pick == null) return;
      Reminders.scheduleDaily(
        ref.read(settingsProvider),
        todayWritten: pick.written,
        question: pick.question.fullTitle,
        lastWritten: _lastWritten(),
        nextWeek: pick.nextWeek,
      );
    });
    // Les pages vues dans l'app ne feront pas l'objet d'une notification « mes proches ont écrit ».
    ref.listen(libraryProvider, (previous, next) {
      final library = next.valueOrNull;
      if (library == null) return;
      Reminders.rememberKnownAnswers(ref.read(sharedPrefsProvider), library.answers.map((a) => a.id));
    });

    ref.listen(configProvider, (previous, next) {
      final config = next.valueOrNull;
      if (config == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkMinVersion(config));
    });

    final settings = ref.watch(settingsProvider);
    final offline = ref.watch(offlineProvider);

    return MaterialApp.router(
      // La police de lecture est lue à la construction des styles : on reconstruit tout quand elle change.
      // Pareil pour la langue : tous les textes sont relus.
      key: ValueKey((settings.readingFont, settings.language)),
      title: tr('Raconte Moi Ton Histoire'),
      locale: Locale(I18n.code),
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      debugShowCheckedModeBanner: false,
      theme: BookTheme.light(),
      routerConfig: appRouter,
      scaffoldMessengerKey: scaffoldMessengerKey,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final scaler = TextScaler.linear(media.textScaler.scale(1) * settings.textScale);
        final app = Stack(
          children: [
            // Compte banni : le serveur refuse tout, on ne montre plus que l'écran « accès suspendu ».
            ValueListenableBuilder<bool>(
              valueListenable: accountBanned,
              builder: (context, banned, _) => banned ? const SuspendedScreen() : child ?? const SizedBox.shrink(),
            ),
            if (offline && !accountBanned.value) const Positioned(top: 0, left: 0, right: 0, child: Material(type: MaterialType.transparency, child: OfflineRibbon())),
            if (_showCover) LaunchCover(onOpened: () => setState(() => _showCover = false)),
          ],
        );
        // Site web sur grand écran (1920 px à 100 %) : tout est agrandi jusqu'à 25 %, comme un
        // zoom du navigateur à 125 %, pour que le livre ne flotte pas au milieu d'un grand vide.
        final zoom = kIsWeb ? (media.size.width / 1536).clamp(1.0, 1.25) : 1.0;
        if (zoom > 1.0) {
          final size = media.size / zoom;
          return MediaQuery(
            data: media.copyWith(
              textScaler: scaler,
              size: size,
              padding: media.padding / zoom,
              viewPadding: media.viewPadding / zoom,
              viewInsets: media.viewInsets / zoom,
            ),
            child: FittedBox(
              fit: BoxFit.fill,
              alignment: Alignment.topLeft,
              child: SizedBox(width: size.width, height: size.height, child: app),
            ),
          );
        }
        return MediaQuery(data: media.copyWith(textScaler: scaler), child: app);
      },
    );
  }
}
