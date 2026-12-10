import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../core/router/navigation.dart';
import '../../state/local_store.dart';
import '../../state/providers.dart';
import '../widgets/stamps.dart';
import 'home_screen.dart' show RibbonProgress;
import 'settings_screen.dart' show editAvatar, renameMe;
import '../widgets/avatars.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/book_page.dart';
import '../widgets/memory_card.dart';
import '../widgets/ornaments.dart';
import '../widgets/profile_features.dart';
import '../../core/router/routes.dart';

/// Profil du lecteur courant ([userId] nul) ou d'un membre de la famille.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key, this.userId});

  final String? userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final backLabel = userId == null ? null : 'Retour';
    return AsyncBook<Library>(
      value: ref.watch(libraryProvider),
      backLabel: backLabel,
      builder: (library) {
        final isMe = userId == null || userId == library.me.id;
        final person = isMe ? library.me : library.person(userId!);
        final families = isMe ? library.families.length : library.families.where((f) => f.members.any((m) => m.id == person.id)).length;
        final days = daysSince(person.createdAt);
        final memories = library.latestAnswers(userId: person.id, limit: 20);

        return BookPage(
          backLabel: backLabel,
          onRefresh: () => refreshBook(ref),
          children: [
            _ExLibris(
              person: person,
              isMe: isMe,
              onRename: isMe ? () => renameMe(context, ref) : null,
              onSettings: isMe ? () => context.push(Routes.settings) : null,
              onCard: isMe && !ref.watch(isDemoProvider) ? () => context.push(Routes.readerCard) : null,
              onAvatar: isMe && !ref.watch(isDemoProvider) ? () => editAvatar(context, ref) : null,
            ),
            if (!isMe) ProfileActions(person: person, library: library),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(child: StatTile(label: 'Pages écrites', value: '${library.pagesWrittenBy(person.id)}', color: BookColors.slate)),
                const SizedBox(width: 10),
                Expanded(child: StatTile(label: 'Familles', value: families > 0 ? '$families' : '—', color: BookColors.slate)),
                const SizedBox(width: 10),
                Expanded(child: StatTile(label: 'Jours', value: days?.toString() ?? '—', color: BookColors.slate)),
              ],
            ),
            const SizedBox(height: 12),
            _RichStats(library: library, person: person),
            ProfileExtras(person: person, library: library, isMe: isMe),
            if (!isMe) ..._unread(context, ref, library, person),
            if (isMe) ...[
              const OrnamentDivider(label: 'Mes chapitres', padding: EdgeInsets.only(top: 26, bottom: 12)),
              for (final c in library.categories)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    onTap: () => context.openChapter(c.id),
                    child: Row(
                      children: [
                        SizedBox(width: 110, child: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: BookText.body(size: 14.5))),
                        const SizedBox(width: 8),
                        Expanded(child: RibbonProgress(value: library.myProgressIn(c.id), color: c.color ?? BookColors.chapter(library.chapterNumber(c.id) - 1))),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 46,
                          child: Text('${library.myPagesIn(c.id)}/${library.questionsOf(c.id).length}',
                              textAlign: TextAlign.right, style: BookText.caption(size: 13)),
                        ),
                      ],
                    ),
                  ),
                ),
              const OrnamentDivider(label: 'Carnet de timbres', padding: EdgeInsets.only(top: 22, bottom: 12)),
              StampBook(library: library),
            ],
            if (isMe) ...[
              const OrnamentDivider(label: 'Tes derniers souvenirs', padding: EdgeInsets.only(top: 28, bottom: 18)),
              if (memories.isEmpty) const EmptyNote('Tu n\'as encore écrit aucune page.'),
              for (final answer in memories) MemoryCard(answer: answer, library: library),
            ] else ...[
              const SizedBox(height: 22),
              Center(
                child: FilledButton.icon(
                  onPressed: library.pagesWrittenBy(person.id) == 0 ? null : () => context.openMemoriesOf(person.id),
                  icon: const Icon(Icons.auto_stories_rounded),
                  label: Text(library.pagesWrittenBy(person.id) == 0
                      ? 'Aucun souvenir écrit pour l\'instant'
                      : 'Lire ses souvenirs (${library.pagesWrittenBy(person.id)})'),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  /// Profil d'un proche : ses pages que tu n'as pas encore ouvertes.
  List<Widget> _unread(BuildContext context, WidgetRef ref, Library library, Person person) {
    final store = ref.watch(localStoreProvider);
    final unread = library.answersBy(person.id).where((a) => !store.isSeen(a.id, a.lastUpdated)).toList();
    if (unread.isEmpty) return const [];
    return [
      OrnamentDivider(label: 'Pas encore lues (${unread.length})', padding: const EdgeInsets.only(top: 26, bottom: 14)),
      for (final a in unread.take(5)) MemoryCard(answer: a, library: library),
    ];
  }
}

/// Statistiques enrichies : mots écrits, chapitre préféré, plus longue et première page.
class _RichStats extends StatelessWidget {
  const _RichStats({required this.library, required this.person});

  final Library library;
  final Person person;

  @override
  Widget build(BuildContext context) {
    final words = library.wordsWrittenBy(person.id);
    final favorite = library.favoriteChapterOf(person.id);
    final longest = library.longestAnswerOf(person.id);
    final first = library.firstAnswerOf(person.id);
    final streak = library.streakOf(person.id, DateTime.now());
    if (words == 0) return const SizedBox.shrink();
    Widget line(IconData icon, String text, {VoidCallback? onTap}) => InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Icon(icon, size: 18, color: BookColors.slate),
                const SizedBox(width: 10),
                Expanded(child: Text(text, style: BookText.body(size: 15, color: BookColors.inkSoft))),
              ],
            ),
          ),
        );
    return Column(
      children: [
        line(Icons.edit_note_rounded, '${pluralize(words, 'mot écrit', 'mots écrits')}, environ ${readingTime('x ' * words).replaceAll(' de lecture', '')} de lecture'),
        if (favorite != null) line(Icons.favorite_border_rounded, 'Chapitre préféré : ${favorite.title}'),
        if (longest != null)
          line(
            Icons.straighten_rounded,
            'Plus longue page : « ${library.question(longest.questionId)?.fullTitle ?? ''} »',
            onTap: () => context.openQuestion(longest.questionId),
          ),
        if (first != null) line(Icons.flag_outlined, 'Première page écrite ${relativeFrenchDate(first.lastUpdated)}'),
        if (streak >= 2) line(Icons.local_fire_department_outlined, '$streak jours d\'affilée'),
        // Le rang d'écrivain : touche pour savoir comment le livre s'épaissit.
        Builder(builder: (context) {
          final pages = library.pagesWrittenBy(person.id);
          final next = WriterRank.nextFor(pages);
          return line(
            Icons.auto_stories_outlined,
            '${WriterRank.nameFor(pages)}${next == null ? '' : ' · encore ${pluralize(next.$1 - pages, 'page')} pour « ${next.$2} »'}',
            onTap: () => showBookToast(
                'Chaque page écrite épaissit le livre sur l\'étagère de la famille, et chaque rang ajoute une dorure sur sa tranche.'),
          );
        }),
      ],
    );
  }
}

/// Ex-libris : l'étiquette collée à l'intérieur de la couverture, au nom du propriétaire du livre.
class _ExLibris extends StatelessWidget {
  const _ExLibris({required this.person, required this.isMe, this.onRename, this.onSettings, this.onCard, this.onAvatar});

  final Person person;
  final bool isMe;
  final VoidCallback? onRename;
  final VoidCallback? onSettings;
  final VoidCallback? onCard;
  final VoidCallback? onAvatar;

  Future<void> _copyId() async {
    await Clipboard.setData(ClipboardData(text: person.readerCode));
    showBookToast('Code lecteur copié.');
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        border: Border.all(color: BookColors.gold, width: 1.3),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
        decoration: BoxDecoration(
          color: BookColors.paperLight.withValues(alpha: 0.8),
          border: Border.all(color: BookColors.goldLight, width: 0.8),
          borderRadius: BorderRadius.circular(2),
        ),
        child: Column(
          children: [
            Row(
              children: [
                SizedBox(
                  width: 44,
                  child: onCard == null
                      ? null
                      : IconButton(
                          tooltip: 'Ma carte de lecteur',
                          onPressed: onCard,
                          icon: const Icon(Icons.qr_code_2_rounded, size: 21, color: BookColors.inkSoft),
                        ),
                ),
                Expanded(
                  child: Text('CE LIVRE APPARTIENT À', textAlign: TextAlign.center, style: BookText.label(size: 12).copyWith(letterSpacing: 2.5)),
                ),
                SizedBox(
                  width: 44,
                  child: onSettings == null
                      ? null
                      : IconButton(
                          tooltip: 'Réglages',
                          onPressed: onSettings,
                          icon: const Icon(Icons.settings_outlined, size: 21, color: BookColors.inkSoft),
                        ),
                ),
              ],
            ),
            const OrnamentDivider(padding: EdgeInsets.symmetric(vertical: 10, horizontal: 50)),
            Stack(
              clipBehavior: Clip.none,
              children: [
                PersonAvatar(person: person, size: 88, onTap: onAvatar),
                if (onAvatar != null)
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: BookColors.paperLight,
                          shape: BoxShape.circle,
                          border: Border.all(color: BookColors.line),
                        ),
                        child: const Icon(Icons.photo_camera_outlined, size: 15, color: BookColors.inkSoft),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (onRename != null) const SizedBox(width: 40),
                Flexible(
                  child: Text(person.displayName, textAlign: TextAlign.center, style: BookText.display(size: 29)),
                ),
                if (onRename != null)
                  IconButton(
                    tooltip: 'Modifier mon nom',
                    onPressed: onRename,
                    icon: const Icon(Icons.edit_outlined, size: 20, color: BookColors.inkSoft),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            InkWell(
              onTap: _copyId,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Code lecteur ${person.readerCode}', style: BookText.caption(size: 15)),
                    const SizedBox(width: 6),
                    const Icon(Icons.copy_rounded, size: 14, color: BookColors.inkFaint),
                  ],
                ),
              ),
            ),
            if (person.email.isNotEmpty)
              Text(person.email, style: BookText.caption(size: 13.5, color: BookColors.inkFaint)),
            if (isMe) ...[
              const SizedBox(height: 6),
              Text(
                'Donne ce code à tes proches pour qu\'ils t\'invitent dans leur famille.',
                textAlign: TextAlign.center,
                style: BookText.caption(size: 13, color: BookColors.inkFaint),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Tous les souvenirs d'un proche, dans l'ordre du livre (chapitre puis page).
class PersonMemoriesScreen extends ConsumerWidget {
  const PersonMemoriesScreen({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncBook<Library>(
      value: ref.watch(libraryProvider),
      backLabel: 'Retour',
      builder: (library) {
        final person = library.person(userId);
        final order = {for (final (i, q) in library.questions.indexed) q.id: i};
        final answers = library.answersBy(userId)
          ..sort((a, b) => (order[a.questionId] ?? 1 << 30).compareTo(order[b.questionId] ?? 1 << 30));
        return BookPage(
          backLabel: 'Retour',
          onRefresh: () => refreshBook(ref),
          children: [
            Row(
              children: [
                PersonAvatar(person: person, size: 52, onTap: () => context.pop()),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Les souvenirs de', style: BookText.caption(size: 14)),
                      Text(person.displayName, style: BookText.display(size: 28)),
                    ],
                  ),
                ),
              ],
            ),
            const OrnamentDivider(padding: EdgeInsets.symmetric(vertical: 18, horizontal: 40)),
            if (answers.isEmpty) const EmptyNote('Aucune page écrite pour l\'instant.'),
            for (final answer in answers) MemoryCard(answer: answer, library: library),
          ],
        );
      },
    );
  }
}
