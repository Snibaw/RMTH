import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/router/keys.dart';
import 'core/services/reminders.dart';
import 'core/theme/book_theme.dart';
import 'state/daily.dart';
import 'state/local_store.dart';
import 'state/providers.dart';
import 'state/settings.dart';
import 'ui/widgets/ambiance.dart';
import 'ui/widgets/book_dialogs.dart';
import 'ui/widgets/launch_cover.dart';

class RmthApp extends ConsumerStatefulWidget {
  const RmthApp({super.key});

  @override
  ConsumerState<RmthApp> createState() => _RmthAppState();
}

class _RmthAppState extends ConsumerState<RmthApp> with WidgetsBindingObserver {
  /// Au retour dans l'app après ce délai, les données sont rechargées.
  static const _refreshAfter = Duration(minutes: 3);

  bool _offlineDialogOpen = false;
  DateTime? _pausedAt;
  late bool _showCover;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final store = ref.read(localStoreProvider);
    _showCover = ref.read(settingsProvider).coverOnLaunch &&
        store.onboardingDone &&
        Reminders.launchRoute == null &&
        store.shouldShowCover(DateTime.now());
    if (_showCover) store.markCoverShown(DateTime.now());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
        _pausedAt = DateTime.now();
        ref.read(localStoreProvider).touchVisit();
      case AppLifecycleState.resumed:
        final pausedAt = _pausedAt;
        _pausedAt = null;
        if (pausedAt != null && DateTime.now().difference(pausedAt) >= _refreshAfter) {
          refreshBook(ref);
        }
      default:
        break;
    }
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
    // Relance du soir : reprogrammée à chaque fois que le souvenir du jour change.
    ref.listen(dailyPickProvider, (previous, next) {
      final settings = ref.read(settingsProvider);
      final pick = next.valueOrNull;
      Reminders.scheduleEveningNudge(
        enabled: settings.eveningNudge && pick != null && !pick.written,
        questionId: pick?.question.id,
        question: pick?.question.fullTitle,
      );
    });

    final settings = ref.watch(settingsProvider);
    final offline = ref.watch(offlineProvider);

    return MaterialApp.router(
      // La police de lecture est lue à la construction des styles : on reconstruit tout quand elle change.
      key: ValueKey(settings.readingFont),
      title: 'Raconte-moi ton histoire',
      debugShowCheckedModeBanner: false,
      theme: BookTheme.light(),
      routerConfig: appRouter,
      scaffoldMessengerKey: scaffoldMessengerKey,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final scaler = TextScaler.linear(media.textScaler.scale(1) * settings.textScale);
        return MediaQuery(
          data: media.copyWith(textScaler: scaler),
          child: PaperAmbiance(
            theme: settings.paperTheme,
            child: Stack(
              children: [
                child ?? const SizedBox.shrink(),
                if (offline) const Positioned(top: 0, left: 0, right: 0, child: OfflineRibbon()),
                if (_showCover) LaunchCover(onOpened: () => setState(() => _showCover = false)),
              ],
            ),
          ),
        );
      },
    );
  }
}
