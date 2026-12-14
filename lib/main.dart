import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/app_info.dart';
import 'core/i18n/i18n.dart';
import 'core/router/app_router.dart';
import 'core/services/push.dart';
import 'core/services/reminders.dart';
import 'data/rmth_api.dart';
import 'state/providers.dart';
import 'core/utils/app_log.dart';
import 'core/router/routes.dart';

/// Charge les polices de l'app (livrées dans assets/google_fonts) avant la première image : sans
/// ça, le site affichait d'abord une police de secours puis sautait sur la vraie une demi-seconde
/// plus tard. L'écran « Le livre s'ouvre… » du site reste affiché pendant ce temps.
Future<void> _preloadFonts() async {
  for (final w in [FontWeight.w400, FontWeight.w500, FontWeight.w600, FontWeight.w700]) {
    GoogleFonts.lora(fontWeight: w);
    GoogleFonts.lora(fontWeight: w, fontStyle: FontStyle.italic);
  }
  for (final w in [FontWeight.w400, FontWeight.w600, FontWeight.w700, FontWeight.w800]) {
    GoogleFonts.nunito(fontWeight: w);
  }
  GoogleFonts.caveat(fontWeight: FontWeight.w600);
  GoogleFonts.atkinsonHyperlegible();
  GoogleFonts.atkinsonHyperlegible(fontWeight: FontWeight.w700);
  try {
    await GoogleFonts.pendingFonts().timeout(const Duration(seconds: 4));
  } catch (_) {
    // Trop long ou introuvable : l'app démarre quand même avec la police de secours.
  }
}

Future<void> main() async {
  // Site web : de vraies adresses (rmth.pages.dev/lecteur/CODE) plutôt que des « #/… ».
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  // Téléphone : en portrait. Tablette : dans tous les sens (double page en paysage).
  final view = PlatformDispatcher.instance.views.first;
  final shortest = view.physicalSize.shortestSide / view.devicePixelRatio;
  await SystemChrome.setPreferredOrientations(
    shortest >= 600 ? DeviceOrientation.values : [DeviceOrientation.portraitUp],
  );
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );

  final prefs = await SharedPreferences.getInstance();
  // Langue de l'app (Réglages, ou celle du téléphone) avant le premier texte affiché.
  I18n.applyFromSettingsJson(prefs.getString('settings'));
  await loadAppInfo();
  await _preloadFonts();
  await RmthApi.init();
  // Le site web n'a pas de notifications (ni rappels, ni réveils Firebase).
  if (!kIsWeb) {
    await Reminders.init();
    await Push.init();
  }

  // Une session ouverte (Google, e-mail ou mode démo) retrouve son livre.
  final api = RmthApi(Supabase.instance.client);
  _reportCrashes(api);
  final onboarded = (prefs.getBool('onboardingDone') ?? false) && api.isSignedIn;
  appRouter = createRouter(initialLocation: onboarded ? '/accueil' : '/bienvenue');
  Reminders.onOpen = openFromNotification;
  final launch = Reminders.launchRoute;
  if (onboarded && launch != null) {
    WidgetsBinding.instance.addPostFrameCallback((_) => openFromNotification(launch));
  }

  runApp(
    ProviderScope(
      overrides: [sharedPrefsProvider.overrideWithValue(prefs)],
      child: const RmthApp(),
    ),
  );
}

/// Rapports de plantage : l'erreur et sa pile partent au serveur (jamais le contenu des pages),
/// pour qu'un proche qui « n'arrive pas à écrire » laisse une trace. Cinq au plus par séance.
void _reportCrashes(RmthApi api) {
  final sent = <String>{};
  void send(Object error, StackTrace? stack) {
    if (kDebugMode || sent.length >= 5) return;
    // Jamais le message complet d'une erreur (il peut recopier du texte écrit) : son type, et la
    // première ligne seulement si elle est courte et sans guillemets.
    final first = error.toString().split('\n').first;
    final key = first.length <= 120 && !first.contains('"') && !first.contains("'")
        ? '${error.runtimeType} : $first'
        : '${error.runtimeType}';
    if (!sent.add(key)) return;
    api.sendCrash(key, stack?.toString() ?? '', appVersion: appVersion, device: deviceLabel);
  }

  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    previous?.call(details);
    send(details.exception, details.stack);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    AppLog.warn('Erreur non rattrapée', error, stack);
    send(error, stack);
    return true;
  };
}

/// Lien direct d'une notification : l'accueil, ou la page d'écriture posée par-dessus.
void openFromNotification(String route) {
  if (route.startsWith('/ecrire/')) {
    appRouter.go(Routes.home);
    appRouter.push(route);
  } else {
    appRouter.go(route);
  }
}
