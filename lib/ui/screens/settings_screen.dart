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
        backLabel: 'Réglages',
        children: [
          const _Section('Mon livre'),
          _Tile(
            icon: Icons.edit_outlined,
            title: 'Mon nom',
            subtitle: me?.displayName ?? '…',
            onTap: me == null ? null : () => renameMe(context, ref),
          ),
          if (demo)
            _Tile(
              icon: Icons.verified_user_outlined,
              title: 'Mode démo : créer mon compte',
              subtitle: 'Google ou e-mail : tu gardes ton livre, et tu peux partager avec ta famille',
              onTap: () => context.push(Routes.createAccount),
            )
          else ...[
            _Tile(
              icon: Icons.qr_code_2_rounded,
              title: 'Ma carte de lecteur',
              subtitle: me == null ? null : 'Code ${me.readerCode} : QR code, partage, copie à garder',
              onTap: () => context.push(Routes.readerCard),
            ),
            _Tile(
              icon: Icons.cloud_done_outlined,
              title: 'Mon compte',
              subtitle: me == null ? null : 'Livre gardé avec ${me.email.isEmpty ? 'ton compte' : me.email}',
            ),
          ],
          _Tile(
            icon: Icons.cake_outlined,
            title: 'Mon anniversaire',
            subtitle: me?.birthday == null ? 'Pour que tes proches y pensent' : formatFrenchDate(me!.birthday),
            onTap: me == null ? null : () => pickBirthday(context, ref),
          ),
          if (!demo)
          _Tile(
            icon: Icons.account_circle_outlined,
            title: 'Ma photo de profil',
            subtitle: me?.avatarPath == null ? 'Pour que tes proches te reconnaissent' : 'Changer ou retirer ma photo',
            onTap: me == null ? null : () => editAvatar(context, ref),
          ),

          const _Section('Lecture'),
          _TextSizeCard(
            value: settings.textScale,
            onChanged: (v) => notifier.update((s) => s.copyWith(textScale: v)),
          ),
          const SizedBox(height: 12),
          _Choice<ReadingFont>(
            title: 'Police de lecture',
            value: settings.readingFont,
            options: const {ReadingFont.classic: 'Classique', ReadingFont.legible: 'Très lisible'},
            onChanged: (v) => set((s) => s.copyWith(readingFont: v)),
          ),

          // Pas de notifications sur le site web (choix de Snibaw).
          if (!kIsWeb) ...[
          const _Section('Notifications'),
          _Switch(
            title: 'Rappel quotidien',
            subtitle: settings.reminderEnabled
                ? "Chaque jour à ${_time(settings.reminderHour, settings.reminderMinute)}, si la question de la semaine n'est pas encore écrite"
                : "Une notification par jour tant que la question de la semaine n'est pas écrite",
            value: settings.reminderEnabled,
            onChanged: (v) => setReminders((s) => s.copyWith(reminderEnabled: v)),
          ),
          if (settings.reminderEnabled)
            _Tile(
              icon: Icons.schedule_rounded,
              title: 'Heure du rappel',
              subtitle: _time(settings.reminderHour, settings.reminderMinute),
              onTap: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay(hour: settings.reminderHour, minute: settings.reminderMinute),
                  helpText: 'Heure du rappel',
                );
                if (picked == null) return;
                await setReminders((s) => s.copyWith(reminderHour: picked.hour, reminderMinute: picked.minute));
              },
            ),
          _Switch(
            title: 'Résumé du lundi',
            subtitle: 'Ce qui s\'est passé dans tes familles pendant la semaine',
            value: settings.weeklySummary,
            onChanged: (v) async {
              set((s) => s.copyWith(weeklySummary: v));
              if (v) await Reminders.requestPermission();
              await Reminders.watchFamily(ref.read(settingsProvider).wantsBackgroundChecks);
            },
          ),
          _Switch(
            title: 'Quand mes proches écrivent',
            subtitle: "Nouvelles pages, questions, réactions, petits mots et anniversaires",
            value: settings.familyNotify,
            onChanged: (v) async {
              set((s) => s.copyWith(familyNotify: v));
              if (v) await Reminders.requestPermission();
              await Reminders.watchFamily(ref.read(settingsProvider).wantsBackgroundChecks);
            },
          ),
          ],

          const _Section('Sons et vibrations'),
          _Switch(
            title: 'Sons',
            subtitle: 'Page qui tourne, livre qu\'on ouvre, tampon, enveloppe',
            value: settings.sounds,
            onChanged: (v) {
              set((s) => s.copyWith(sounds: v));
              if (v) BookFeedback.play(BookSound.page);
            },
          ),
          _Switch(
            title: 'Vibrations légères',
            value: settings.haptics,
            onChanged: (v) => set((s) => s.copyWith(haptics: v)),
          ),

          if (isAdmin) ...[
            const _Section('Administration'),
            _Tile(
              icon: Icons.admin_panel_settings_outlined,
              title: 'Tableau de bord',
              subtitle: 'Signalements, questions, comptes, classement…',
              onTap: () => context.push(Routes.reports),
            ),
          ],

          const _Section('Données'),
          _Tile(
            icon: Icons.refresh_rounded,
            title: 'Synchroniser avec le serveur',
            subtitle: 'Récupère les dernières pages de ta famille',
            onTap: () {
              retryEverything(ref);
              showBookToast('Livre synchronisé.');
            },
          ),
          _Tile(
            icon: Icons.cleaning_services_outlined,
            title: 'Vider le cache',
            subtitle: 'Efface la copie gardée pour la lecture hors ligne',
            onTap: () async {
              await ref.read(apiProvider).clearCache();
              showBookToast('Copie locale effacée.');
            },
          ),
          _Tile(
            icon: Icons.delete_outline_rounded,
            title: 'Corbeille',
            subtitle: library == null || library.trash.isEmpty
                ? 'Les pages effacées y restent 30 jours'
                : '${library.trash.length} page(s) récupérable(s)',
            onTap: () => context.push(Routes.trash),
          ),
          _Tile(
            icon: Icons.feedback_outlined,
            title: 'Une idée, un souci ?',
            subtitle: 'Écrire à l\'équipe',
            onTap: () => sendFeedback(context, ref),
          ),
          if (!demo)
          _Tile(
            icon: Icons.lightbulb_outline_rounded,
            title: 'Proposer une question',
            subtitle: 'Elle pourra devenir la question de la semaine',
            onTap: () => suggestQuestion(context, ref),
          ),
          _Tile(
            icon: Icons.info_outline_rounded,
            title: 'À propos',
            subtitle: 'Confidentialité, conditions d\'utilisation, contact',
            onTap: () => context.push(Routes.about),
          ),
          const _Section('Compte'),
          _Tile(
            icon: Icons.logout_rounded,
            title: 'Me déconnecter',
            subtitle: demo
                ? 'Attention : en mode démo, ton livre d\'essai sera perdu'
                : 'Ton livre reste gardé : tu le retrouves en te reconnectant',
            onTap: () => signOut(context, ref),
          ),
          if (!demo)
          _Tile(
            icon: Icons.devices_other_rounded,
            title: 'Me déconnecter de tous mes appareils',
            subtitle: 'Téléphone perdu ou volé : ferme ton compte partout, y compris ici',
            onTap: () => signOut(context, ref, everywhere: true),
          ),
          _Tile(
            icon: Icons.delete_sweep_outlined,
            title: 'Effacer toutes mes pages',
            subtitle: library == null ? null : '${library.myPagesCount} page(s) écrite(s)',
            destructive: true,
            onTap: library == null || library.myPagesCount == 0 ? null : () => _deleteAll(context, ref, library),
          ),
          _Tile(
            icon: Icons.person_off_outlined,
            title: 'Supprimer mon compte',
            subtitle: 'Efface ton livre et tout ce qu\'il contient',
            destructive: true,
            onTap: () => deleteMyAccount(context, ref),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              'Version $appVersion',
              style: BookText.caption(size: 13, color: BookColors.inkFaint),
            ),
          ),

          const SizedBox(height: 40),
        ],
      ),
    );
  }

  static String _time(int h, int m) => '${h.toString().padLeft(2, '0')} h ${m.toString().padLeft(2, '0')}';

  Future<void> _deleteAll(BuildContext context, WidgetRef ref, Library library) async {
    final first = await showBookConfirm(
      context,
      title: 'Effacer toutes tes pages ?',
      message: 'Tes ${library.myPagesCount} page(s) vont partir à la corbeille : tu pourras les récupérer pendant 30 jours.',
      confirmLabel: 'Continuer',
      destructive: true,
    );
    if (!first || !context.mounted) return;
    final second = await showBookConfirm(
      context,
      title: 'Vraiment tout effacer ?',
      message: 'Ta famille ne les verra plus.',
      confirmLabel: 'Tout effacer',
      destructive: true,
    );
    if (!second) return;
    await runBookAction(() async {
      final count = await ref.read(bookActionsProvider).deleteAllMyAnswers();
      return '$count page(s) mise(s) à la corbeille.';
    });
  }
}

/// Changer son nom (depuis les réglages, l'ex-libris ou l'accueil de bienvenue).
Future<void> renameMe(BuildContext context, WidgetRef ref) async {
  final me = await ref.read(sessionProvider.future);
  if (!context.mounted) return;
  final values = await showBookTextInput(
    context,
    title: 'Ton nom dans le livre',
    fields: [
      BookField(label: 'Prénom', initialValue: me.firstname),
      BookField(label: 'Nom', initialValue: me.lastname, optional: true),
    ],
    confirmLabel: 'Enregistrer',
  );
  if (values == null) return;
  await runBookAction(() => ref.read(bookActionsProvider).rename(values[0], values[1]), successFallback: 'Nom mis à jour.');
}

/// Se déconnecter de ce téléphone (ou de tous avec [everywhere]), puis revenir à la page de connexion.
Future<void> signOut(BuildContext context, WidgetRef ref, {bool everywhere = false}) async {
  final demo = ref.read(isDemoProvider);
  final ok = demo
      ? await showBookConfirm(
          context,
          title: 'Quitter le mode démo ?',
          message: 'Sans compte, ton livre d\'essai ne pourra pas être retrouvé : il sera perdu. '
              'Pour le garder, crée plutôt ton compte (Réglages › Mode démo).',
          confirmLabel: 'Quitter et perdre mon livre',
          destructive: true,
        )
      : await showBookConfirm(
    context,
    title: everywhere ? 'Me déconnecter partout ?' : 'Me déconnecter ?',
    message: everywhere
        ? 'Ton compte sera fermé sur tous les téléphones où il est ouvert, y compris celui-ci. '
            'Ton livre reste gardé avec ton compte : tu le retrouveras en te reconnectant.'
        : 'Ton livre reste gardé avec ton compte. Tu le retrouveras en te reconnectant.',
    confirmLabel: everywhere ? 'Tout déconnecter' : 'Me déconnecter',
    destructive: everywhere,
  );
  if (!ok) return;
  if (everywhere) {
    try {
      await ref.read(sessionProvider.notifier).signOut(everywhere: true);
    } catch (_) {
      showBookToast('Impossible pour le moment : vérifie ta connexion internet et réessaie.');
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
    title: 'Supprimer mon compte ?',
    message: 'Ton livre, tes pages, tes photos, tes enregistrements et tes petits mots seront effacés. '
        'Les familles que tu as créées passeront à un autre membre.',
    confirmLabel: 'Continuer',
    destructive: true,
  );
  if (!first || !context.mounted) return;
  final second = await showBookConfirm(
    context,
    title: 'Vraiment tout supprimer ?',
    message: 'C\'est définitif. Pense à télécharger tes données avant si tu veux en garder une copie.',
    confirmLabel: 'Supprimer mon compte',
    destructive: true,
  );
  if (!second) return;
  final ok = await runBookAction(() async {
    await ref.read(sessionProvider.notifier).deleteAccount();
    await ref.read(localStoreProvider).clearReaderData();
    retryEverything(ref);
    return 'Ton compte a été supprimé.';
  });
  if (ok && context.mounted) context.go(Routes.welcome);
}

/// Envoyer une idée ou signaler un souci.
Future<void> sendFeedback(BuildContext context, WidgetRef ref) async {
  final values = await showBookTextInput(
    context,
    title: 'Une idée, un souci ?',
    message: 'Ton message arrive directement à l\'équipe, avec la version de l\'app et le modèle de téléphone.',
    fields: const [
      BookField(label: 'Titre', hint: 'Ex. : la photo ne s\'envoie pas'),
      BookField(
        label: 'Ton message',
        hint: 'Raconte en détail : ce que tu faisais, ce qui s\'est passé, ce que tu attendais…',
        multiline: true,
      ),
    ],
    confirmLabel: 'Envoyer',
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
    return 'Merci, ton message est bien parti !';
  });
}

/// Proposer une question : l'administrateur l'accepte (elle rejoint la file des questions de la
/// semaine) ou la refuse.
Future<void> suggestQuestion(BuildContext context, WidgetRef ref) async {
  final values = await showBookTextInput(
    context,
    title: 'Proposer une question',
    message: 'Si elle est retenue, elle deviendra un jour la question de la semaine, pour tout le monde.',
    fields: const [BookField(label: 'Ta question', hint: 'Ex. : Quel était ton jeu préféré dans la cour de récré ?')],
    confirmLabel: 'Proposer',
  );
  final text = values?.first.trim() ?? '';
  if (text.isEmpty) return;
  await runBookAction(() async {
    await ref.read(apiProvider).suggestQuestion(text);
    return 'Merci ! Ta question a bien été envoyée.';
  });
}

/// Photo de profil : prise ou choisie, réduite, puis rangée dans le dossier du livre.
Future<void> editAvatar(BuildContext context, WidgetRef ref) async {
  final me = ref.read(sessionProvider).valueOrNull;
  if (me == null) return;
  final choice = await showBookChoice<String>(
    context,
    title: 'Ma photo de profil',
    options: [
      ('camera', 'Prendre une photo', null),
      ('gallery', 'Choisir dans la galerie', null),
      if (me.avatarPath != null) ('remove', 'Retirer ma photo', null),
    ],
  );
  if (choice == null) return;
  if (choice == 'remove') {
    await runBookAction(() async {
      await ref.read(bookActionsProvider).updateProfile({'avatar_path': null});
      return 'Photo retirée.';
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
    showBookToast('Impossible d\'ouvrir les photos.', error: true);
    return;
  }
  if (file == null) return;
  final bytes = await file.readAsBytes();
  await runBookAction(() async {
    final path = await ref.read(apiProvider).uploadFile(bytes, extension: 'jpg', contentType: 'image/jpeg');
    await ref.read(bookActionsProvider).updateProfile({'avatar_path': path});
    return 'Nouvelle photo de profil !';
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
    helpText: 'Ta date de naissance',
    initialEntryMode: DatePickerEntryMode.input,
  );
  if (picked == null) return;
  final day = '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
  await runBookAction(() async {
    await ref.read(bookActionsProvider).updateProfile({'birthday': day});
    return 'Date enregistrée : tes proches seront prévenus le jour venu.';
  });
}
