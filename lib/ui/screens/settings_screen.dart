import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/app_info.dart';
import '../../core/services/book_feedback.dart';
import '../../core/services/reminders.dart';
import '../../core/theme/book_theme.dart';
import '../../core/web/download.dart' show reloadAt;
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../state/daily.dart';
import '../../state/local_store.dart';
import '../../state/providers.dart';
import '../../data/models/models.dart';
import '../../state/settings.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/book_page.dart';
import '../widgets/book_rows.dart';
import '../widgets/ornaments.dart';
import '../../core/router/routes.dart';
import '../../core/limits.dart';
import '../../core/i18n/i18n.dart';

export '../../core/app_info.dart' show appVersion;

part 'settings_screen/settings_widgets.dart';

/// Réglages : le compte, le confort de lecture, les rappels et les données.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final library = ref.watch(libraryProvider).valueOrNull;
    final me = ref.watch(sessionProvider).valueOrNull;
    final isAdmin = ref.watch(isAppAdminProvider).valueOrNull ?? false;
    final demo = ref.watch(isDemoProvider);

    void set(AppSettings Function(AppSettings s) change) {
      BookFeedback.tap();
      notifier.update(change);
    }

    Future<void> setReminders(AppSettings Function(AppSettings s) change) async {
      set(change);
      final next = ref.read(settingsProvider);
      if (next.reminderEnabled) await Reminders.requestPermission();
      final pick = ref.read(dailyPickProvider).valueOrNull;
      DateTime? last;
      for (final Answer a in library?.answersBy(library.me.id) ?? const <Answer>[]) {
        if (a.lastUpdated != null && (last == null || a.lastUpdated!.isAfter(last))) last = a.lastUpdated;
      }
      await Reminders.scheduleDaily(next, todayWritten: pick?.written ?? false, question: pick?.question.fullTitle, lastWritten: last, nextWeek: pick?.nextWeek);
    }

    return Scaffold(
      body: BookPage(
        backLabel: tr('Réglages'),
        children: [
          _Section(tr('Mon livre')),
          _Tile(
            icon: Icons.edit_outlined,
            title: tr('Mon nom'),
            subtitle: me?.displayName ?? '…',
            onTap: me == null ? null : () => renameMe(context, ref),
          ),
          if (demo)
            _Tile(
              icon: Icons.verified_user_outlined,
              title: tr('Mode démo : créer mon compte'),
              subtitle: tr('Google ou e-mail : tu gardes ton livre, et tu peux partager avec ta famille'),
              onTap: () => context.push(Routes.createAccount),
            )
          else ...[
            _Tile(
              icon: Icons.qr_code_2_rounded,
              title: tr('Ma carte de lecteur'),
              subtitle: me == null ? null : tr('Code {0} : QR code, partage, copie à garder', [me.readerCode]),
              onTap: () => context.push(Routes.readerCard),
            ),
            _Tile(
              icon: Icons.cloud_done_outlined,
              title: tr('Mon compte'),
              subtitle: me == null ? null : tr('Livre gardé avec {0}', [me.email.isEmpty ? tr('ton compte') : me.email]),
            ),
          ],
          _Tile(
            icon: Icons.cake_outlined,
            title: tr('Mon anniversaire'),
            subtitle: me?.birthday == null ? tr('Pour que tes proches y pensent') : formatFrenchDate(me!.birthday),
            onTap: me == null ? null : () => pickBirthday(context, ref),
          ),
          if (!demo)
          _Tile(
            icon: Icons.account_circle_outlined,
            title: tr('Ma photo de profil'),
            subtitle: me?.avatarPath == null ? tr('Pour que tes proches te reconnaissent') : tr('Changer ou retirer ma photo'),
            onTap: me == null ? null : () => editAvatar(context, ref),
          ),

          _Section(tr('Lecture')),
          _TextSizeCard(
            value: settings.textScale,
            onChanged: (v) => notifier.update((s) => s.copyWith(textScale: v)),
          ),
          const SizedBox(height: 12),
          _Choice<ReadingFont>(
            title: tr('Police de lecture'),
            value: settings.readingFont,
            options: {ReadingFont.classic: tr('Classique'), ReadingFont.legible: tr('Très lisible')},
            onChanged: (v) => set((s) => s.copyWith(readingFont: v)),
          ),
          const SizedBox(height: 12),
          _Choice<String>(
            title: 'Langue · Language',
            value: settings.language,
            options: {
              'auto': kIsWeb ? tr('Celle du navigateur') : tr('Celle du téléphone'),
              'fr': 'Français',
              'en': 'English',
            },
            onChanged: (v) async {
              if (kIsWeb) {
                set((s) => s.copyWith(language: v));
              } else {
                // Le rappel du jour est réécrit dans la nouvelle langue.
                await setReminders((s) => s.copyWith(language: v));
              }
              // Chapitres, questions et pages sont relus dans la nouvelle langue.
              ref.invalidate(catalogProvider);
              await refreshBook(ref);
            },
          ),

          // Pas de notifications sur le site web (choix de Snibaw).
          if (!kIsWeb) ...[
          _Section(tr('Notifications')),
          _Switch(
            title: tr('Rappel quotidien'),
            subtitle: settings.reminderEnabled
                ? tr('Chaque jour à {0}, si la question de la semaine n\'est pas encore écrite', [_time(settings.reminderHour, settings.reminderMinute)])
                : tr('Une notification par jour tant que la question de la semaine n\'est pas écrite'),
            value: settings.reminderEnabled,
            onChanged: (v) => setReminders((s) => s.copyWith(reminderEnabled: v)),
          ),
          if (settings.reminderEnabled)
            _Tile(
              icon: Icons.schedule_rounded,
              title: tr('Heure du rappel'),
              subtitle: _time(settings.reminderHour, settings.reminderMinute),
              onTap: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay(hour: settings.reminderHour, minute: settings.reminderMinute),
                  helpText: tr('Heure du rappel'),
                );
                if (picked == null) return;
                await setReminders((s) => s.copyWith(reminderHour: picked.hour, reminderMinute: picked.minute));
              },
            ),
          _Switch(
            title: tr('Résumé du lundi'),
            subtitle: tr('Ce qui s\'est passé dans tes familles pendant la semaine'),
            value: settings.weeklySummary,
            onChanged: (v) async {
              set((s) => s.copyWith(weeklySummary: v));
              if (v) await Reminders.requestPermission();
              await Reminders.watchFamily(ref.read(settingsProvider).wantsBackgroundChecks);
            },
          ),
          _Switch(
            title: tr('Quand mes proches écrivent'),
            subtitle: tr('Nouvelles pages, questions, réactions, petits mots et anniversaires'),
            value: settings.familyNotify,
            onChanged: (v) async {
              set((s) => s.copyWith(familyNotify: v));
              if (v) await Reminders.requestPermission();
              await Reminders.watchFamily(ref.read(settingsProvider).wantsBackgroundChecks);
            },
          ),
          ],

          _Section(tr('Sons et vibrations')),
          _Switch(
            title: tr('Sons'),
            subtitle: tr('Page qui tourne, livre qu\'on ouvre, tampon, enveloppe'),
            value: settings.sounds,
            onChanged: (v) {
              set((s) => s.copyWith(sounds: v));
              if (v) BookFeedback.play(BookSound.page);
            },
          ),
          _Switch(
            title: tr('Vibrations légères'),
            value: settings.haptics,
            onChanged: (v) => set((s) => s.copyWith(haptics: v)),
          ),

          if (isAdmin) ...[
            _Section(tr('Administration')),
            _Tile(
              icon: Icons.admin_panel_settings_outlined,
              title: tr('Tableau de bord'),
              subtitle: tr('Signalements, questions, comptes, classement…'),
              onTap: () => context.push(Routes.reports),
            ),
          ],

          _Section(tr('Données')),
          _Tile(
            icon: Icons.refresh_rounded,
            title: tr('Synchroniser avec le serveur'),
            subtitle: tr('Récupère les dernières pages de ta famille'),
            onTap: () {
              retryEverything(ref);
              showBookToast(tr('Livre synchronisé.'));
            },
          ),
          _Tile(
            icon: Icons.cleaning_services_outlined,
            title: tr('Vider le cache'),
            subtitle: tr('Efface la copie gardée pour la lecture hors ligne'),
            onTap: () async {
              await ref.read(apiProvider).clearCache();
              showBookToast(tr('Copie locale effacée.'));
            },
          ),
          _Tile(
            icon: Icons.delete_outline_rounded,
            title: tr('Corbeille'),
            subtitle: library == null || library.trash.isEmpty
                ? tr('Les pages effacées y restent 30 jours')
                : tr('{0} page(s) récupérable(s)', [library.trash.length]),
            onTap: () => context.push(Routes.trash),
          ),
          _Tile(
            icon: Icons.feedback_outlined,
            title: tr('Une idée, un souci ?'),
            subtitle: tr('Écrire à l\'équipe'),
            onTap: () => sendFeedback(context, ref),
          ),
          if (!demo)
          _Tile(
            icon: Icons.lightbulb_outline_rounded,
            title: tr('Proposer une question'),
            subtitle: tr('Elle pourra devenir la question de la semaine'),
            onTap: () => suggestQuestion(context, ref),
          ),
          _Tile(
            icon: Icons.info_outline_rounded,
            title: tr('À propos'),
            subtitle: tr('Confidentialité, conditions d\'utilisation, contact'),
            onTap: () => context.push(Routes.about),
          ),
          _Section(tr('Compte')),
          _Tile(
            icon: Icons.logout_rounded,
            title: tr('Me déconnecter'),
            subtitle: demo
                ? tr('Attention : en mode démo, ton livre d\'essai sera perdu')
                : tr('Ton livre reste gardé : tu le retrouves en te reconnectant'),
            onTap: () => signOut(context, ref),
          ),
          if (!demo)
          _Tile(
            icon: Icons.devices_other_rounded,
            title: tr('Me déconnecter de tous mes appareils'),
            subtitle: tr('Téléphone perdu ou volé : ferme ton compte partout, y compris ici'),
            onTap: () => signOut(context, ref, everywhere: true),
          ),
          _Tile(
            icon: Icons.delete_sweep_outlined,
            title: tr('Effacer toutes mes pages'),
            subtitle: library == null ? null : tr('{0} page(s) écrite(s)', [library.myPagesCount]),
            destructive: true,
            onTap: library == null || library.myPagesCount == 0 ? null : () => _deleteAll(context, ref, library),
          ),
          _Tile(
            icon: Icons.person_off_outlined,
            title: tr('Supprimer mon compte'),
            subtitle: tr('Efface ton livre et tout ce qu\'il contient'),
            destructive: true,
            onTap: () => deleteMyAccount(context, ref),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              tr('Version {0}', [appVersion]),
              style: BookText.caption(size: 13, color: BookColors.inkFaint),
            ),
          ),

          const SizedBox(height: 40),
        ],
      ),
    );
  }

  static String _time(int h, int m) => formatTime(h, m);

  Future<void> _deleteAll(BuildContext context, WidgetRef ref, Library library) async {
    final first = await showBookConfirm(
      context,
      title: tr('Effacer toutes tes pages ?'),
      message: tr('Tes {0} page(s) vont partir à la corbeille : tu pourras les récupérer pendant 30 jours.', [library.myPagesCount]),
      confirmLabel: tr('Continuer'),
      destructive: true,
    );
    if (!first || !context.mounted) return;
    final second = await showBookConfirm(
      context,
      title: tr('Vraiment tout effacer ?'),
      message: tr('Ta famille ne les verra plus.'),
      confirmLabel: tr('Tout effacer'),
      destructive: true,
    );
    if (!second) return;
    await runBookAction(() async {
      final count = await ref.read(bookActionsProvider).deleteAllMyAnswers();
      return tr('{0} page(s) mise(s) à la corbeille.', [count]);
    });
  }
}

/// Changer son nom (depuis les réglages, l'ex-libris ou l'accueil de bienvenue).
Future<void> renameMe(BuildContext context, WidgetRef ref) async {
  final me = await ref.read(sessionProvider.future);
  if (!context.mounted) return;
  final values = await showBookTextInput(
    context,
    title: tr('Ton nom dans le livre'),
    fields: [
      BookField(label: tr('Prénom'), initialValue: me.firstname),
      BookField(label: tr('Nom'), initialValue: me.lastname, optional: true),
    ],
    confirmLabel: tr('Enregistrer'),
  );
  if (values == null) return;
  await runBookAction(() => ref.read(bookActionsProvider).rename(values[0], values[1]), successFallback: tr('Nom mis à jour.'));
}

/// Se déconnecter de ce téléphone (ou de tous avec [everywhere]), puis revenir à la page de connexion.
Future<void> signOut(BuildContext context, WidgetRef ref, {bool everywhere = false}) async {
  final demo = ref.read(isDemoProvider);
  final ok = demo
      ? await showBookConfirm(
          context,
          title: tr('Quitter le mode démo ?'),
          message: tr('Sans compte, ton livre d\'essai ne pourra pas être retrouvé : il sera perdu. Pour le garder, crée plutôt ton compte (Réglages › Mode démo).'),
          confirmLabel: tr('Quitter et perdre mon livre'),
          destructive: true,
        )
      : await showBookConfirm(
    context,
    title: everywhere ? tr('Me déconnecter partout ?') : tr('Me déconnecter ?'),
    message: everywhere
        ? tr('Ton compte sera fermé sur tous les téléphones où il est ouvert, y compris celui-ci. Ton livre reste gardé avec ton compte : tu le retrouveras en te reconnectant.')
        : tr('Ton livre reste gardé avec ton compte. Tu le retrouveras en te reconnectant.'),
    confirmLabel: everywhere ? tr('Tout déconnecter') : tr('Me déconnecter'),
    destructive: everywhere,
  );
  if (!ok) return;
  if (everywhere) {
    try {
      await ref.read(sessionProvider.notifier).signOut(everywhere: true);
    } catch (_) {
      showBookToast(tr('Impossible pour le moment : vérifie ta connexion internet et réessaie.'));
      return;
    }
  } else {
    await ref.read(sessionProvider.notifier).signOut();
  }
  await ref.read(localStoreProvider).clearReaderData();
  // Site web : on recharge la page, tout repart de l'accueil (plus rien du livre en mémoire).
  if (kIsWeb) {
    reloadAt('/');
    return;
  }
  retryEverything(ref);
  if (context.mounted) context.go(Routes.welcome);
}

/// Supprimer son compte et tout son contenu, avec double confirmation.
Future<void> deleteMyAccount(BuildContext context, WidgetRef ref) async {
  final first = await showBookConfirm(
    context,
    title: tr('Supprimer mon compte ?'),
    message: tr('Ton livre, tes pages, tes photos, tes enregistrements et tes petits mots seront effacés. Les familles que tu as créées passeront à un autre membre.'),
    confirmLabel: tr('Continuer'),
    destructive: true,
  );
  if (!first || !context.mounted) return;
  final second = await showBookConfirm(
    context,
    title: tr('Vraiment tout supprimer ?'),
    message: tr('C\'est définitif. Pense à télécharger tes données avant si tu veux en garder une copie.'),
    confirmLabel: tr('Supprimer mon compte'),
    destructive: true,
  );
  if (!second) return;
  final ok = await runBookAction(() async {
    await ref.read(sessionProvider.notifier).deleteAccount();
    await ref.read(localStoreProvider).clearReaderData();
    retryEverything(ref);
    return tr('Ton compte a été supprimé.');
  });
  if (ok && context.mounted) context.go(Routes.welcome);
}

/// Envoyer une idée ou signaler un souci.
Future<void> sendFeedback(BuildContext context, WidgetRef ref) async {
  final values = await showBookTextInput(
    context,
    title: tr('Une idée, un souci ?'),
    message: tr('Ton message arrive directement à l\'équipe, avec la version de l\'app et le modèle de téléphone.'),
    fields: [
      BookField(label: tr('Titre'), hint: tr('Ex. : la photo ne s\'envoie pas')),
      BookField(
        label: tr('Ton message'),
        hint: tr('Raconte en détail : ce que tu faisais, ce qui s\'est passé, ce que tu attendais…'),
        multiline: true,
      ),
    ],
    confirmLabel: tr('Envoyer'),
  );
  if (values == null) return;
  final title = values[0].trim();
  final text = values[1].trim();
  if (text.isEmpty) return;
  await runBookAction(() async {
    await ref.read(apiProvider).sendFeedback(
          text,
          title: title,
          appVersion: appVersion,
          device: deviceLabel,
        );
    return tr('Merci, ton message est bien parti !');
  });
}

/// Proposer une question : l'administrateur l'accepte (elle rejoint la file des questions de la
/// semaine) ou la refuse.
Future<void> suggestQuestion(BuildContext context, WidgetRef ref) async {
  final values = await showBookTextInput(
    context,
    title: tr('Proposer une question'),
    message: tr('Si elle est retenue, elle deviendra un jour la question de la semaine, pour tout le monde.'),
    fields: [BookField(label: tr('Ta question'), hint: tr('Ex. : Quel était ton jeu préféré dans la cour de récré ?'))],
    confirmLabel: tr('Proposer'),
  );
  final text = values?.first.trim() ?? '';
  if (text.isEmpty) return;
  await runBookAction(() async {
    await ref.read(apiProvider).suggestQuestion(text);
    return tr('Merci ! Ta question a bien été envoyée.');
  });
}

/// Photo de profil : prise ou choisie, réduite, puis rangée dans le dossier du livre.
Future<void> editAvatar(BuildContext context, WidgetRef ref) async {
  final me = ref.read(sessionProvider).valueOrNull;
  if (me == null) return;
  final choice = await showBookChoice<String>(
    context,
    title: tr('Ma photo de profil'),
    options: [
      ('camera', tr('Prendre une photo'), null),
      ('gallery', tr('Choisir dans la galerie'), null),
      if (me.avatarPath != null) ('remove', tr('Retirer ma photo'), null),
    ],
  );
  if (choice == null) return;
  if (choice == 'remove') {
    await runBookAction(() async {
      await ref.read(bookActionsProvider).updateProfile({'avatar_path': null});
      return tr('Photo retirée.');
    });
    return;
  }
  final XFile? file;
  try {
    file = await ImagePicker().pickImage(
      source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
      maxWidth: Limits.avatarMaxSide,
      maxHeight: Limits.avatarMaxSide,
      imageQuality: Limits.avatarQuality,
      preferredCameraDevice: CameraDevice.front,
    );
  } catch (_) {
    showBookToast(tr('Impossible d\'ouvrir les photos.'), error: true);
    return;
  }
  if (file == null) return;
  final bytes = await file.readAsBytes();
  await runBookAction(() async {
    final path = await ref.read(apiProvider).uploadFile(bytes, extension: 'jpg', contentType: 'image/jpeg');
    await ref.read(bookActionsProvider).updateProfile({'avatar_path': path});
    return tr('Nouvelle photo de profil !');
  });
}

/// Date d'anniversaire (rappelée aux proches).
Future<void> pickBirthday(BuildContext context, WidgetRef ref) async {
  final me = ref.read(sessionProvider).valueOrNull;
  final picked = await showDatePicker(
    context: context,
    initialDate: me?.birthday ?? DateTime(1960, 1, 1),
    firstDate: DateTime(1900),
    lastDate: DateTime.now(),
    helpText: tr('Ta date de naissance'),
    initialEntryMode: DatePickerEntryMode.input,
  );
  if (picked == null) return;
  final day = '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
  await runBookAction(() async {
    await ref.read(bookActionsProvider).updateProfile({'birthday': day});
    return tr('Date enregistrée : tes proches seront prévenus le jour venu.');
  });
}
