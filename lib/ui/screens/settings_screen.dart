import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_exception.dart';
import '../../core/services/book_feedback.dart';
import '../../core/services/reminders.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../state/daily.dart';
import '../../state/local_store.dart';
import '../../state/providers.dart';
import '../../state/settings.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/book_page.dart';
import '../widgets/book_rows.dart';
import '../widgets/ornaments.dart';

const appVersion = '0.3.0';

/// Réglages : le compte, le confort de lecture, les rappels et les données.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final library = ref.watch(libraryProvider).valueOrNull;
    final me = ref.watch(sessionProvider).valueOrNull;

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
      for (final a in library?.answersBy(library.me.id) ?? const []) {
        if (a.lastUpdated != null && (last == null || a.lastUpdated!.isAfter(last))) last = a.lastUpdated;
      }
      await Reminders.scheduleDaily(next, todayWritten: pick?.written ?? false, question: pick?.question.fullTitle, lastWritten: last);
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
          _Tile(
            icon: Icons.qr_code_2_rounded,
            title: 'Ma carte de lecteur',
            subtitle: me == null ? null : 'Code ${me.readerCode} : QR code, partage, copie à garder',
            onTap: () => context.push('/carte'),
          ),
          _Tile(
            icon: Icons.cloud_done_outlined,
            title: 'Sauvegarder mon livre',
            subtitle: me == null
                ? null
                : me.isAnonymous
                    ? 'Relie ton compte Google pour ne jamais perdre ton livre'
                    : 'Sauvegardé avec ${me.email.isEmpty ? 'ton compte Google' : me.email}',
            onTap: me == null || !me.isAnonymous ? null : () => saveBook(context, ref),
          ),
          _Tile(
            icon: Icons.restore_page_outlined,
            title: 'Retrouver mon livre',
            subtitle: 'Reprendre sur ce téléphone le livre relié à ton compte Google',
            onTap: () => recoverBook(context, ref),
          ),
          _Tile(
            icon: Icons.cake_outlined,
            title: 'Mon anniversaire',
            subtitle: me?.birthday == null ? 'Pour que tes proches y pensent' : formatFrenchDate(me!.birthday),
            onTap: me == null ? null : () => pickBirthday(context, ref),
          ),
          _Tile(
            icon: Icons.shield_outlined,
            title: 'Gardien de mon livre',
            subtitle: me?.guardianId == null
                ? 'Un proche qui pourra garder ton livre, même privé, si tu ne l\'ouvres plus pendant un an'
                : 'Gardé par ${library?.person(me!.guardianId!).displayName ?? '…'}',
            onTap: me == null ? null : () => pickGuardian(context, ref),
          ),
          _Tile(
            icon: Icons.tune_rounded,
            title: 'Mon profil de questions',
            subtitle: 'Masquer les questions qui ne te concernent pas',
            onTap: me == null ? null : () => editTraits(context, ref),
          ),
          _Tile(
            icon: Icons.library_add_outlined,
            title: 'Packs de questions',
            subtitle: 'Vie professionnelle, recettes, voyages, fêtes…',
            onTap: () => context.push('/packs'),
          ),
          _Tile(
            icon: Icons.link_rounded,
            title: 'Mes liens de lecture',
            subtitle: 'Faire lire ton livre à quelqu\'un qui n\'a pas l\'app',
            onTap: () => context.push('/liens'),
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
          _Choice<PaperTheme>(
            title: 'Ambiance du papier',
            value: settings.paperTheme,
            options: const {
              PaperTheme.light: 'Clair',
              PaperTheme.sepia: 'Sépia',
              PaperTheme.candle: 'À la bougie',
              PaperTheme.auto: 'Selon l\'heure',
            },
            onChanged: (v) => set((s) => s.copyWith(paperTheme: v)),
          ),
          _Choice<AnimationLevel>(
            title: 'Animations',
            value: settings.animations,
            options: const {
              AnimationLevel.full: 'Complètes',
              AnimationLevel.reduced: 'Réduites',
              AnimationLevel.none: 'Aucune',
            },
            onChanged: (v) => set((s) => s.copyWith(animations: v)),
          ),

          const _Section('Notifications'),
          _Switch(
            title: 'Rappel quotidien',
            subtitle: settings.reminderEnabled
                ? "Chaque jour à ${_time(settings.reminderHour, settings.reminderMinute)}, si le souvenir du jour n'est pas encore écrit"
                : "Une notification par jour pour le souvenir du jour, s'il n'est pas encore écrit",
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
          if (settings.reminderEnabled)
            _Switch(
              title: 'Rappel doux',
              subtitle: 'Seulement si tu n\'as rien écrit depuis 3 jours',
              value: settings.gentleReminder,
              onChanged: (v) => setReminders((s) => s.copyWith(gentleReminder: v)),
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
            subtitle: "Nouvelles pages, questions, réactions, petits mots, capsules et anniversaires",
            value: settings.familyNotify,
            onChanged: (v) async {
              set((s) => s.copyWith(familyNotify: v));
              if (v) await Reminders.requestPermission();
              await Reminders.watchFamily(ref.read(settingsProvider).wantsBackgroundChecks);
            },
          ),

          const _Section('Sons et vibrations'),
          _Switch(
            title: 'Sons',
            subtitle: 'Page qui tourne, cachet, enveloppe',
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
            onTap: () => context.push('/corbeille'),
          ),
          _Tile(
            icon: Icons.download_rounded,
            title: 'Télécharger mes données',
            subtitle: 'Tout ton livre dans un fichier',
            onTap: () => exportMyData(ref),
          ),
          _Tile(
            icon: Icons.feedback_outlined,
            title: 'Une idée, un souci ?',
            subtitle: 'Écrire à l\'équipe',
            onTap: () => sendFeedback(context, ref),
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

/// Relier un compte Google au livre actuel, pour le retrouver après une désinstallation.
Future<void> saveBook(BuildContext context, WidgetRef ref) async {
  try {
    final linked = await ref.read(sessionProvider.notifier).linkGoogle();
    if (linked) {
      showBookToast('Ton livre est sauvegardé : tu le retrouveras avec ce compte Google.');
      return;
    }
  } on ApiException catch (e) {
    if (!e.isNetwork && !e.isCancelled) showBookToast(e.userMessage, error: true);
    return;
  }
  if (!context.mounted) return;
  // Ce compte Google a déjà un livre : proposer de passer dessus.
  final switchBook = await showBookConfirm(
    context,
    title: 'Ce compte a déjà un livre',
    message: 'Ce compte Google est relié à un autre livre. Veux-tu ouvrir ce livre-là sur ce téléphone ? '
        'Le livre actuel, non sauvegardé, sera abandonné.',
    confirmLabel: 'Ouvrir l\'autre livre',
    destructive: true,
  );
  if (switchBook && context.mounted) await _switchToGoogleBook(ref);
}

/// Reprendre sur ce téléphone le livre relié à un compte Google. Renvoie vrai si c'est fait.
Future<bool> recoverBook(BuildContext context, WidgetRef ref) async {
  final me = ref.read(sessionProvider).valueOrNull;
  final library = ref.read(libraryProvider).valueOrNull;
  if (me != null && me.isAnonymous && (library?.myPagesCount ?? 0) > 0) {
    final ok = await showBookConfirm(
      context,
      title: 'Retrouver mon livre',
      message: 'Le livre actuel de ce téléphone n\'est pas sauvegardé : il sera remplacé par celui de ton compte Google.',
      confirmLabel: 'Continuer',
      destructive: true,
    );
    if (!ok) return false;
  }
  return _switchToGoogleBook(ref);
}

Future<bool> _switchToGoogleBook(WidgetRef ref) async {
  try {
    final person = await ref.read(sessionProvider.notifier).signInWithGoogle();
    await ref.read(localStoreProvider).clearReaderData();
    retryEverything(ref);
    showBookToast('Bon retour, ${person.displayName} !');
    return true;
  } on ApiException catch (e) {
    if (!e.isNetwork && !e.isCancelled) showBookToast(e.userMessage, error: true);
    return false;
  }
}

/// Télécharger toutes ses données (fichier JSON partagé).
Future<void> exportMyData(WidgetRef ref) async {
  await runBookAction(() async {
    final json = await ref.read(apiProvider).exportMyData();
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(Uint8List.fromList(utf8.encode(json)), mimeType: 'application/json', name: 'mon-livre.json')],
      text: 'Mes données de Raconte-moi ton histoire',
    ));
    return null;
  });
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
    return 'Ton compte a été supprimé. Un livre neuf t\'attend.';
  });
  if (ok && context.mounted) context.go('/accueil');
}

/// Envoyer une idée ou signaler un souci.
Future<void> sendFeedback(BuildContext context, WidgetRef ref) async {
  final values = await showBookTextInput(
    context,
    title: 'Une idée, un souci ?',
    message: 'Ton message arrive directement à l\'équipe, avec la version de l\'app et le modèle de téléphone.',
    fields: const [BookField(label: 'Ton message', hint: 'Il serait bien de…')],
    confirmLabel: 'Envoyer',
  );
  final text = values?.first.trim() ?? '';
  if (text.isEmpty) return;
  await runBookAction(() async {
    await ref.read(apiProvider).sendFeedback(
          text,
          appVersion: appVersion,
          device: '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
        );
    return 'Merci, ton message est bien parti !';
  });
}

/// Choisir son gardien parmi les membres de ses familles.
Future<void> pickGuardian(BuildContext context, WidgetRef ref) async {
  final library = ref.read(libraryProvider).valueOrNull;
  final me = ref.read(sessionProvider).valueOrNull;
  if (library == null || me == null) return;
  final people = library.knownPeople.where((p) => p.id != me.id && !p.isManaged).toList();
  if (people.isEmpty) {
    showBookToast('Rejoins d\'abord une famille pour choisir un gardien.');
    return;
  }
  final choice = await showBookChoice<String>(
    context,
    title: 'Gardien de mon livre',
    selected: me.guardianId ?? '',
    options: [
      ('', 'Personne', null),
      for (final p in people) (p.id, p.displayName, null),
    ],
  );
  if (choice == null) return;
  await runBookAction(
    () async {
      await ref.read(bookActionsProvider).setGuardian(choice.isEmpty ? null : choice);
      return null;
    },
    successFallback: choice.isEmpty ? 'Plus de gardien.' : 'Gardien choisi.',
  );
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

/// Petit profil qui masque les questions qui ne nous concernent pas.
Future<void> editTraits(BuildContext context, WidgetRef ref) async {
  final me = ref.read(sessionProvider).valueOrNull;
  if (me == null) return;
  final traits = {...me.traits};
  const options = [
    ('sans_enfants', 'Je n\'ai pas d\'enfants'),
    ('sans_couple', 'Je n\'ai pas vécu en couple'),
    ('sans_travail', 'Je n\'ai pas travaillé'),
    ('sans_armee', 'Je n\'ai pas fait de service militaire'),
  ];
  final result = await showDialog<Set<String>>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text('Mon profil de questions', style: BookText.heading(size: 22)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Les questions qui ne te concernent pas seront masquées de ton livre.',
                style: BookText.caption(size: 14.5)),
            for (final (key, label) in options)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: traits.contains(key),
                title: Text(label, style: BookText.body(size: 15.5)),
                onChanged: (v) => setState(() => v == true ? traits.add(key) : traits.remove(key)),
              ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, traits), child: const Text('Enregistrer')),
        ],
      ),
    ),
  );
  if (result == null) return;
  await runBookAction(() async {
    await ref.read(bookActionsProvider).updateProfile({'traits': result.toList()});
    return 'Ton livre a été ajusté.';
  });
}

class _Section extends StatelessWidget {
  const _Section(this.label);

  final String label;

  @override
  Widget build(BuildContext context) =>
      OrnamentDivider(label: label, padding: const EdgeInsets.only(top: 26, bottom: 12));
}

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.title, this.subtitle, this.onTap, this.destructive = false});

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? BookColors.seal : BookColors.ink;
    return _Row(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: destructive ? BookColors.seal : BookColors.leather, size: 22),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: BookText.body(size: 16.5, color: onTap == null ? BookColors.inkFaint : color)),
                  if (subtitle != null) Text(subtitle!, style: BookText.caption(size: 13.5)),
                ],
              ),
            ),
            if (onTap != null) const Icon(Icons.chevron_right_rounded, color: BookColors.inkFaint),
          ],
        ),
    );
  }
}

class _Switch extends StatelessWidget {
  const _Switch({required this.title, required this.value, required this.onChanged, this.subtitle});

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return _Row(
        padding: const EdgeInsets.fromLTRB(4, 8, 0, 8),
        onTap: () => onChanged(!value),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: BookText.body(size: 16.5)),
                  if (subtitle != null) Text(subtitle!, style: BookText.caption(size: 13.5)),
                ],
              ),
            ),
            Switch(
              value: value,
              onChanged: onChanged,
              activeThumbColor: BookColors.paperLight,
              activeTrackColor: BookColors.sage,
            ),
          ],
        ),
    );
  }
}

/// Une ligne de réglage, posée directement sur la page, séparée par un trait fin.
class _Row extends StatelessWidget {
  const _Row({required this.child, required this.padding, this.onTap});

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: padding,
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: BookColors.line, width: 0.8))),
        child: child,
      ),
    );
  }
}

class _Choice<T> extends StatelessWidget {
  const _Choice({required this.title, required this.value, required this.options, required this.onChanged});

  final String title;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: BookText.body(size: 16.5)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final entry in options.entries)
                _Pill(label: entry.value, selected: entry.key == value, onTap: () => onChanged(entry.key)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    const accent = BookColors.terracotta;
    return Material(
      color: selected ? accent.withValues(alpha: 0.85) : BookColors.paperLight,
      shape: StadiumBorder(side: BorderSide(color: selected ? accent : BookColors.line)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Text(
            label,
            style: BookText.label(size: 13, color: selected ? Colors.white : BookColors.inkSoft).copyWith(letterSpacing: 0.4),
          ),
        ),
      ),
    );
  }
}

/// Curseur de taille du texte, avec un aperçu de page.
class _TextSizeCard extends StatelessWidget {
  const _TextSizeCard({required this.value, required this.onChanged});

  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 0, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Taille du texte', style: BookText.body(size: 16.5))),
              Text('${(value * 100).round()} %', style: BookText.label(size: 13, color: BookColors.leather)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Il était une fois, dans la cuisine de grand-mère, une odeur de confiture qui flottait jusqu\'au jardin…',
            style: BookText.prose(size: 16.5),
          ),
          Row(
            children: [
              Text('A', style: BookText.body(size: 14, color: BookColors.inkSoft)),
              Expanded(
                child: Slider(
                  value: value,
                  min: 0.9,
                  max: 1.5,
                  divisions: 12,
                  activeColor: BookColors.terracotta,
                  inactiveColor: BookColors.line,
                  onChanged: onChanged,
                ),
              ),
              Text('A', style: BookText.body(size: 22, color: BookColors.inkSoft)),
            ],
          ),
        ],
      ),
    );
  }
}
