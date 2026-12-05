import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import '../../core/services/book_feedback.dart';
import '../../core/services/reminders.dart';
import '../../core/theme/book_theme.dart';
import '../../data/library.dart';
import '../../state/local_store.dart';
import '../../state/providers.dart';
import '../../state/settings.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/book_page.dart';
import '../widgets/ornaments.dart';
import '../widgets/paper.dart';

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
      await Reminders.applySettings(next);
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
            subtitle: me == null ? null : 'Lecteur n°${me.id} : QR code, partage, copie à garder',
            onTap: () => context.push('/carte'),
          ),
          _Tile(
            icon: Icons.restore_page_outlined,
            title: 'Retrouver mon livre',
            subtitle: 'Reprendre un livre existant sur ce téléphone avec son numéro',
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
          _Switch(
            title: 'Couverture au lancement',
            subtitle: 'Le livre s\'ouvre sur sa couverture, une fois par jour',
            value: settings.coverOnLaunch,
            onChanged: (v) => set((s) => s.copyWith(coverOnLaunch: v)),
          ),
          _Switch(
            title: 'Poussière dans la lumière',
            subtitle: 'Quelques grains qui flottent sur l\'accueil',
            value: settings.ambientDust,
            onChanged: (v) => set((s) => s.copyWith(ambientDust: v)),
          ),
          _Switch(
            title: 'Saisons et fêtes',
            subtitle: 'Un brin de houx en décembre, du muguet le 1er mai…',
            value: settings.seasonal,
            onChanged: (v) => set((s) => s.copyWith(seasonal: v)),
          ),

          const _Section('Rappels'),
          _Switch(
            title: 'Rappel quotidien',
            subtitle: settings.reminderEnabled
                ? 'À ${_time(settings.reminderHour, settings.reminderMinute)}, les jours choisis'
                : 'Une notification pour penser à écrire',
            value: settings.reminderEnabled,
            onChanged: (v) => setReminders((s) => s.copyWith(reminderEnabled: v)),
          ),
          if (settings.reminderEnabled) ...[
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
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 10, top: 2),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var d = 1; d <= 7; d++)
                    _Pill(
                      label: const ['L', 'M', 'M', 'J', 'V', 'S', 'D'][d - 1],
                      selected: settings.reminderDays.contains(d),
                      onTap: () {
                        final days = {...settings.reminderDays};
                        days.contains(d) ? days.remove(d) : days.add(d);
                        if (days.isEmpty) return;
                        setReminders((s) => s.copyWith(reminderDays: days));
                      },
                    ),
                ],
              ),
            ),
          ],
          _Switch(
            title: 'Relance du soir',
            subtitle: 'Un mot doux à 20 h si le souvenir du jour n\'est pas écrit',
            value: settings.eveningNudge,
            onChanged: (v) async {
              set((s) => s.copyWith(eveningNudge: v));
              if (v) await Reminders.requestPermission();
            },
          ),

          const _Section('Souvenir du jour'),
          Text('Il vient des chapitres choisis :', style: BookText.caption(size: 15)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _Pill(
                label: 'Surprends-moi',
                selected: settings.dailyChapters.isEmpty,
                onTap: () => set((s) => s.copyWith(dailyChapters: {})),
              ),
              for (final c in library?.categories ?? const [])
                _Pill(
                  label: c.title,
                  color: c.color,
                  selected: settings.dailyChapters.contains(c.id),
                  onTap: () {
                    final ids = {...settings.dailyChapters};
                    ids.contains(c.id) ? ids.remove(c.id) : ids.add(c.id);
                    set((s) => s.copyWith(dailyChapters: ids));
                  },
                ),
            ],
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
            title: 'Tout recharger',
            onTap: () {
              retryEverything(ref);
              showBookToast('Le livre est rechargé.');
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
              'Version $appVersion · ${ApiClient.baseUrl}',
              style: BookText.caption(size: 13, color: BookColors.inkFaint),
            ),
          ),

          const _Section('À propos'),
          PaperSheet(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Raconte-moi ton histoire', style: BookText.heading(size: 21)),
                const SizedBox(height: 8),
                Text(
                  'Un livre de souvenirs qu\'on écrit en famille, une page par jour. '
                  'Chacun répond aux questions de son côté, et le livre de la famille se remplit '
                  'des histoires de tous.',
                  style: BookText.body(size: 15.5, color: BookColors.inkSoft),
                ),
                const SizedBox(height: 10),
                Text(
                  'Deuxième édition, réécrite à partir de la première version du projet. '
                  'Polices Lora, Nunito, Caveat et Atkinson Hyperlegible (licence OFL).',
                  style: BookText.caption(size: 14),
                ),
              ],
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

/// Reprendre un livre existant avec son numéro de lecteur. Renvoie vrai si c'est fait.
Future<bool> recoverBook(BuildContext context, WidgetRef ref) async {
  final values = await showBookTextInput(
    context,
    title: 'Retrouver mon livre',
    message: 'Saisis le numéro de lecteur de ton ancien livre (sur ta carte de lecteur). '
        'Le livre actuel de ce téléphone sera remplacé : note son numéro si tu veux y revenir.',
    fields: const [BookField(label: 'Numéro de lecteur', numeric: true)],
    confirmLabel: 'Retrouver',
  );
  final id = int.tryParse(values?.first ?? '');
  if (id == null || !context.mounted) return false;
  final current = ref.read(sessionProvider).valueOrNull;
  if (current?.id == id) {
    showBookToast('C\'est déjà ton livre.');
    return true;
  }
  try {
    final person = await ref.read(sessionProvider.notifier).adopt(id);
    await ref.read(localStoreProvider).clearReaderData();
    retryEverything(ref);
    showBookToast('Bon retour, ${person.displayName} !');
    return true;
  } on ApiException catch (e) {
    showBookToast(e.isNetwork ? e.userMessage : 'Aucun livre ne porte ce numéro.', error: true);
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: PaperSheet(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: onTap,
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: PaperSheet(
        padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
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
  const _Pill({required this.label, required this.selected, required this.onTap, this.color});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final accent = color ?? BookColors.terracotta;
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
    return PaperSheet(
      accent: BookColors.rose,
      padding: const EdgeInsets.fromLTRB(22, 14, 14, 10),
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
