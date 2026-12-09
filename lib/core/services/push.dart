import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/app_log.dart';
import 'reminders.dart';

/// Notifications instantanées (Firebase Cloud Messaging).
///
/// Le serveur n'envoie qu'un « réveil » sans contenu : rien de ce qui est écrit dans le livre
/// ne passe par Google. Au réveil, le téléphone fait la même vérification que la tâche horaire
/// ([Reminders.checkFamilyPages]) et affiche lui-même les notifications, avec les mêmes réglages.
/// La tâche horaire reste en secours (téléphone sans services Google, réveil perdu…).
abstract final class Push {
  static bool _ready = false;
  static StreamSubscription<String>? _refresh;

  static Future<void> init() async {
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(pushBackgroundHandler);
      FirebaseMessaging.onMessage.listen((_) => Reminders.checkFamilyPages(fromPush: true));
      _ready = true;
    } catch (e) {
      AppLog.warn('Notifications instantanées indisponibles', e);
    }
  }

  /// Enregistre ce téléphone pour le compte connecté (à chaque lancement : le jeton peut changer).
  static Future<void> register() async {
    if (!_ready) return;
    final db = Supabase.instance.client;
    if (db.auth.currentUser == null) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await db.rpc('register_push_token', params: {'p_token': token});
      _refresh ??= FirebaseMessaging.instance.onTokenRefresh.listen((t) async {
        if (Supabase.instance.client.auth.currentUser == null) return;
        try {
          await Supabase.instance.client.rpc('register_push_token', params: {'p_token': t});
        } catch (e) {
          AppLog.warn('Jeton de notification non enregistré', e);
        }
      });
    } catch (e) {
      AppLog.warn('Jeton de notification non enregistré', e);
    }
  }

  /// Déconnexion : ce téléphone ne doit plus être réveillé pour ce compte.
  static Future<void> unregister() async {
    if (!_ready) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await Supabase.instance.client.rpc('unregister_push_token', params: {'p_token': token});
      await FirebaseMessaging.instance.deleteToken();
    } catch (e) {
      AppLog.warn('Jeton de notification non retiré', e);
    }
  }
}

/// Réveil reçu app fermée ou en arrière-plan (exécuté à part, hors de l'app).
@pragma('vm:entry-point')
Future<void> pushBackgroundHandler(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Reminders.checkFamilyPages(fromPush: true);
  } catch (e) {
    AppLog.warn('Réveil de notification', e);
  }
}
