import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/router/app_router.dart';
import 'core/services/reminders.dart';
import 'data/rmth_api.dart';
import 'state/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );

  final prefs = await SharedPreferences.getInstance();
  await RmthApi.init();
  await Reminders.init();

  // Seule la connexion Google ouvre un livre : une ancienne session invitée est fermée.
  final api = RmthApi(Supabase.instance.client);
  await api.dropGuestSession();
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

/// Lien direct d'une notification : l'accueil, ou la page d'écriture posée par-dessus.
void openFromNotification(String route) {
  if (route.startsWith('/ecrire/')) {
    appRouter.go('/accueil');
    appRouter.push(route);
  } else {
    appRouter.go(route);
  }
}
