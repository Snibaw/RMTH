import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_exception.dart';
import '../../core/services/book_feedback.dart';
import '../../core/services/reminders.dart';
import '../../core/theme/book_theme.dart';
import '../../data/library.dart';
import '../../state/daily.dart';
import '../../state/local_store.dart';
import '../../state/providers.dart';
import '../../state/settings.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/book_page.dart';
import '../widgets/ornaments.dart';

const appVersion = '0.2.0';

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
      await Reminders.scheduleDaily(next, todayWritten: pick?.written ?? false, question: pick?.question.fullTitle);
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
            icon: Icons.mark_email_read_outlined,
            title: 'Sauvegarder mon livre',
            subtitle: me == null
                ? null
                : me.email.isEmpty
                    ? 'Relie ton adresse e-mail pour ne jamais perdre ton livre'
                    : 'Relié à ${me.email}',
            onTap: me == null || me.email.isNotEmpty ? null : () => saveBook(context, ref),
          ),
          _Tile(
            icon: Icons.restore_page_outlined,
            title: 'Retrouver mon livre',
            subtitle: 'Reprendre sur ce téléphone le livre relié à ton adresse e-mail',
            onTap: () => recoverBook(context, ref),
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
          _Switch(
            title: 'Quand mes proches écrivent',
            subtitle: "Être prévenu quand quelqu'un de ta famille répond à une question",
            value: settings.familyNotify,
            onChanged: (v) async {
              set((s) => s.copyWith(familyNotify: v));
              if (v) await Reminders.requestPermission();
              await Reminders.watchFamily(v);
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
            icon: Icons.delete_sweep_outlined,
            title: 'Effacer toutes mes pages',
            subtitle: library == null ? null : '${library.myPagesCount} page(s) écrite(s)',
            destructive: true,
            onTap: library == null || library.myPagesCount == 0 ? null : () => _deleteAll(context, ref, library),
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
      message: 'Tes ${library.myPagesCount} page(s) vont être supprimées du livre, pour toi et pour ta famille.',
      confirmLabel: 'Continuer',
      destructive: true,
    );
    if (!first || !context.mounted) return;
    final second = await showBookConfirm(
      context,
      title: 'Vraiment tout effacer ?',
      message: 'C\'est définitif : on ne pourra pas les retrouver.',
      confirmLabel: 'Tout effacer',
      destructive: true,
    );
    if (!second) return;
    await runBookAction(() async {
      final count = await ref.read(bookActionsProvider).deleteAllMyAnswers();
      return '$count page(s) effacée(s).';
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

/// Demande une adresse e-mail puis le code reçu. Renvoie (adresse, code), ou null si annulé.
/// [send] envoie le code ; s'il échoue, l'erreur est affichée et on s'arrête.
Future<(String, String)?> _askEmailAndCode(
  BuildContext context, {
  required String title,
  required String message,
  required Future<void> Function(String email) send,
}) async {
  final values = await showBookTextInput(
    context,
    title: title,
    message: message,
    fields: const [BookField(label: 'Adresse e-mail', hint: 'prenom@exemple.fr')],
    confirmLabel: 'Recevoir un code',
  );
  final email = values?.first.trim() ?? '';
  if (email.isEmpty || !context.mounted) return null;
  final sent = await runBookAction(() async {
    await send(email);
    return null;
  });
  if (!sent || !context.mounted) return null;
  final code = await showBookTextInput(
    context,
    title: 'Code reçu par e-mail',
    message: 'Un code vient d\'être envoyé à $email. Pense à regarder dans les indésirables.',
    fields: const [BookField(label: 'Code', numeric: true)],
    confirmLabel: 'Valider',
  );
  final token = code?.first.replaceAll(' ', '') ?? '';
  if (token.isEmpty) return null;
  return (email, token);
}

/// Relier une adresse e-mail au livre actuel, pour le retrouver après une désinstallation.
Future<void> saveBook(BuildContext context, WidgetRef ref) async {
  final api = ref.read(apiProvider);
  final answer = await _askEmailAndCode(
    context,
    title: 'Sauvegarder mon livre',
    message: 'Ton livre sera relié à ton adresse e-mail : sur un nouveau téléphone, '
        'tu le retrouveras avec « Retrouver mon livre ».',
    send: api.sendLinkCode,
  );
  if (answer == null) return;
  await runBookAction(() => ref.read(sessionProvider.notifier).confirmLink(answer.$1, answer.$2));
}

/// Reprendre sur ce téléphone le livre relié à une adresse e-mail. Renvoie vrai si c'est fait.
Future<bool> recoverBook(BuildContext context, WidgetRef ref) async {
  final api = ref.read(apiProvider);
  final answer = await _askEmailAndCode(
    context,
    title: 'Retrouver mon livre',
    message: 'Saisis l\'adresse e-mail reliée à ton livre. '
        'Le livre actuel de ce téléphone sera remplacé.',
    send: api.sendRecoveryCode,
  );
  if (answer == null) return false;
  try {
    final person = await ref.read(sessionProvider.notifier).recover(answer.$1, answer.$2);
    await ref.read(localStoreProvider).clearReaderData();
    retryEverything(ref);
    showBookToast('Bon retour, ${person.displayName} !');
    return true;
  } on ApiException catch (e) {
    showBookToast(e.userMessage, error: true);
    return false;
  }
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
