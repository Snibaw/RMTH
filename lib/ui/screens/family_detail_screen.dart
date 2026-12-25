import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Family;
import 'package:go_router/go_router.dart';

import '../../core/router/navigation.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/shelf_rows.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../core/services/book_feedback.dart';
import '../../state/local_store.dart';
import '../../state/providers.dart';
import 'families_screen.dart' show spineColorOf, ShelfBoard;
import 'dart:math' as math;
import 'home_screen.dart' show RibbonProgress;
import 'print_book/print_book_screen.dart' show VipBadge;
import '../widgets/avatars.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/book_page.dart';
import '../widgets/family_features.dart';
import '../widgets/memory_card.dart';
import '../widgets/ornaments.dart';
import '../widgets/gamification.dart';
import '../../core/router/routes.dart';
import '../../core/i18n/i18n.dart';

part 'family_detail_screen/family_parts.dart';

class FamilyDetailScreen extends ConsumerStatefulWidget {
  const FamilyDetailScreen({super.key, required this.familyId});

  final int familyId;

  @override
  ConsumerState<FamilyDetailScreen> createState() => _FamilyDetailScreenState();
}

class _FamilyDetailScreenState extends ConsumerState<FamilyDetailScreen> {
  int? _shelfFrom;

  /// Pages de son volume au dernier passage : le livre s'épaissit sous nos yeux s'il a grandi depuis.
  int _myShelfFrom(Library library) {
    if (_shelfFrom != null) return _shelfFrom!;
    final store = ref.read(localStoreProvider);
    final mine = library.myPagesCount;
    final last = store.shelfPagesShown;
    store.shelfPagesShown = mine;
    return _shelfFrom = last < 0 ? mine : math.min(last, mine);
  }

  /// Auteur dont on affiche les souvenirs (null = toute la famille).
  UserId? _author;
  int _limit = 20;

  /// Inviter : scanner la carte de lecteur d'un proche, ou saisir son code.
  Future<void> _invite(Family family) async {
    // Scanner (aussi sur le site : la caméra du téléphone ou de l'ordinateur) ou taper le code.
    final how = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      backgroundColor: BookColors.paperLight,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Text(tr('Inviter un proche dans « {0} »', [family.name]), style: BookText.heading(size: 20)),
            ),
            ListTile(
              leading: const Icon(Icons.qr_code_scanner_rounded, color: BookColors.leather),
              title: Text(tr('Scanner sa carte de lecteur'), style: BookText.body()),
              subtitle: Text(tr('Le QR code de sa page Réglages › Ma carte'), style: BookText.caption(size: 13.5)),
              onTap: () => Navigator.pop(context, 'scan'),
            ),
            ListTile(
              leading: const Icon(Icons.dialpad_rounded, color: BookColors.leather),
              title: Text(tr('Saisir son code lecteur'), style: BookText.body()),
              onTap: () => Navigator.pop(context, 'type'),
            ),
          ],
        ),
      ),
    );
    if (how == null || !mounted) return;
    String? code;
    if (how == 'scan') {
      code = await context.push<String>(Routes.scanner);
    } else {
      code = await _askCode();
    }
    if (code == null || code.isEmpty) return;
    await runBookAction(
      () => ref.read(bookActionsProvider).inviteToFamily(family.id, code!),
      successFallback: tr('Invitation envoyée.'),
    );
  }

  Future<String?> _askCode() async {
    final values = await showBookTextInput(
      context,
      title: tr('Inviter un proche'),
      message: tr('Saisis son code lecteur : il est inscrit sur sa page Profil.'),
      fields: [BookField(label: tr('Code lecteur'), hint: tr('Ex. K7PM3Q'))],
      confirmLabel: tr('Envoyer l\'invitation'),
    );
    return values?.first.replaceAll(' ', '').toUpperCase();
  }

  Future<void> _leave(Family family) async {
    final confirmed = await showBookConfirm(
      context,
      title: tr('Quitter « {0} » ?', [family.name]),
      message: tr('Tu ne verras plus les souvenirs écrits par cette famille.'),
      confirmLabel: tr('Quitter'),
      destructive: true,
    );
    if (!confirmed) return;
    final success = await runBookAction(
      () => ref.read(bookActionsProvider).leaveFamily(family.id),
      successFallback: tr('Tu as quitté la famille.'),
    );
    if (success && mounted) context.pop();
  }

  /// Liste complète des membres (profil, retrait par le fondateur, invitation, départ),
  /// dans une feuille qui remonte du bas plutôt qu'au milieu de la page.
  void _showMembersSheet(int familyId) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: BookColors.paperLight,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (sheetContext) => Consumer(
        builder: (context, ref, _) {
          final library = ref.watch(libraryProvider).valueOrNull;
          final family = library?.family(familyId);
          if (library == null || family == null) return const SizedBox(height: 120);
          final canInvite = family.canInvite(library.me.id);
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(22, 12, 22, 16),
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(color: BookColors.paperEdge, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(tr('Membres de « {0} »', [family.name]), style: BookText.heading(size: 22)),
                  const SizedBox(height: 8),
                  for (final member in family.members)
                    _MemberRow(
                      member: member,
                      pages: library.pagesWrittenBy(member.id),
                      role: family.roleOf(member.id) ?? 'member',
                      relation: ref.watch(socialProvider).valueOrNull?.relationOf(library.me.id, member.id),
                      onOpen: () => showMemberActions(context, ref, family, member, library),
                    ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (canInvite)
                        OutlinedButton.icon(
                          onPressed: () => _invite(family),
                          icon: const Icon(Icons.person_add_alt_1_outlined, size: 19),
                          label: Text(tr('Inviter un proche')),
                        ),
                      TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: BookColors.seal),
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          _leave(family);
                        },
                        icon: const Icon(Icons.logout_rounded, size: 19),
                        label: Text(tr('Quitter')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AsyncBook<Library>(
      value: ref.watch(libraryProvider),
      backLabel: tr('Familles'),
      builder: (library) {
        final family = library.family(widget.familyId);
        if (family == null) {
          return BookPage(
            backLabel: tr('Familles'),
            children: [EmptyNote(tr('Tu ne fais pas (ou plus) partie de cette famille.'))],
          );
        }
        final days = daysSince(family.createdAt);
        final author = _author == null ? null : family.members.where((m) => m.id == _author).firstOrNull;
        final all = library.latestAnswers(familyId: family.id, userId: author?.id, limit: 100000);
        final memories = all.take(_limit).toList();
        final store = ref.watch(localStoreProvider);
        final active = library.mostActiveThisMonth(family.id, DateTime.now());
        final unanswered = library.unansweredInFamily(family.id);

        return BookPage(
          backLabel: tr('Familles'),
          onRefresh: () => refreshBook(ref),
          children: [
            const SizedBox(height: 4),
            _Cover(family: family, color: spineColorOf(family, store)),
            const SizedBox(height: 14),
            Center(
              child: FilledButton.icon(
                onPressed: library.pagesInFamily(family.id) == 0
                    ? null
                    : () {
                        BookFeedback.play(BookSound.bookOpen);
                        context.push(Routes.familyBook(family.id));
                      },
                icon: const Icon(Icons.auto_stories_rounded),
                label: Text(tr('Ouvrir le livre')),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: OutlinedButton(
                onPressed: library.pagesInFamily(family.id) == 0 ? null : () => context.push(Routes.printBook(family.id)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.menu_book_rounded, size: 19),
                    SizedBox(width: 8),
                    Text(tr('Livre à imprimer')),
                    SizedBox(width: 8),
                    VipBadge(size: 9),
                  ],
                ),
              ),
            ),
            if (family.createdAt != null) ...[
              const SizedBox(height: 6),
              Text(
                tr('Premier chapitre ouvert le {0}', [formatFrenchDate(family.createdAt)]),
                textAlign: TextAlign.center,
                style: BookText.caption(),
              ),
            ],
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(child: StatTile(label: tr('Membres'), value: '${family.members.length}', color: BookColors.rose)),
                const SizedBox(width: 10),
                Expanded(child: StatTile(label: tr('Pages'), value: '${library.pagesInFamily(family.id)}', color: BookColors.rose)),
                const SizedBox(width: 10),
                Expanded(child: StatTile(label: tr('Jours'), value: days?.toString() ?? '—', color: BookColors.rose)),
              ],
            ),
            if (active != null) ...[
              const SizedBox(height: 16),
              Transform.rotate(
                angle: -0.015,
                child: Text(
                  tr('{0} a écrit {1} pages ce mois-ci.', [active.$1.firstname.isNotEmpty ? active.$1.firstname : active.$1.displayName, active.$2]),
                  textAlign: TextAlign.center,
                  style: BookText.hand(size: 20, color: BookColors.terracotta),
                ),
              ),
            ],
            OrnamentDivider(label: tr('Les auteurs'), padding: EdgeInsets.only(top: 26, bottom: 10)),
            _AuthorsStrip(
              family: family,
              library: library,
              myPagesFrom: _myShelfFrom(library),
              selected: _author,
              // Toucher le livre d'un proche ouvre son profil (et de là, tous ses souvenirs).
              onSelect: (id) => context.openReader(id),
              onInvite: () => _invite(family),
            ),
            PostItTip(
              id: 'shelf',
              text: tr('Plus tu écris de pages, plus ton livre s\'épaissit sur l\'étagère. Chaque dorure sur la tranche, c\'est un nouveau rang d\'écrivain.'),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _showMembersSheet(family.id),
                icon: const Icon(Icons.people_alt_outlined, size: 18),
                label: Text(family.canManage(library.me.id) ? tr('Gérer les membres') : tr('Voir les membres')),
              ),
            ),
            const SizedBox(height: 10),
            Center(
              child: FilledButton.icon(
                onPressed: () => askFamilyQuestion(context, ref, library, familyId: family.id),
                icon: const Icon(Icons.forum_outlined, size: 19),
                label: Text(tr('Poser une question à cette famille')),
              ),
            ),
            const SizedBox(height: 10),
            WeeklyQuestionCard(family: family, library: library),
            BirthdaysCard(library: library, familyId: family.id),
            OrnamentDivider(label: tr('Où en est le livre'), padding: EdgeInsets.only(top: 10, bottom: 12)),
            for (final c in library.categories)
              _FamilyChapterProgress(
                title: c.title,
                done: library.familyAnsweredIn(family.id, c.id),
                total: library.questionsOf(c.id).length,
                color: c.color ?? BookColors.chapter(library.chapterNumber(c.id) - 1),
              ),
            if (unanswered.isNotEmpty) ...[
              OrnamentDivider(label: tr('Personne n\'a encore raconté…'), padding: EdgeInsets.only(top: 18, bottom: 10)),
              for (final q in unanswered.take(4))
                InkWell(
                  onTap: () => context.openWriter(q.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        const Icon(Icons.edit_outlined, size: 17, color: BookColors.gold),
                        const SizedBox(width: 10),
                        Expanded(child: Text(q.fullTitle, style: BookText.body(size: 15.5))),
                        Text(tr('Écrire'), style: BookText.label(size: 11, color: BookColors.leather)),
                      ],
                    ),
                  ),
                ),
              if (unanswered.length > 4)
                Text(tr('… et {0} autres pages blanches.', [unanswered.length - 4]), style: BookText.caption(size: 14)),
            ],
            OrnamentDivider(
              label: author == null ? tr('Souvenirs') : tr('Souvenirs de {0}', [author.firstname.isNotEmpty ? author.firstname : author.displayName]),
              padding: const EdgeInsets.only(top: 6, bottom: 14),
            ),
            if (author != null)
              Center(
                child: TextButton(
                  onPressed: () => setState(() => _author = null),
                  child: Text(tr('Voir les souvenirs de toute la famille')),
                ),
              ),
            if (memories.isEmpty)
              EmptyNote(author == null
                  ? tr('Aucun souvenir pour l\'instant dans ce volume.')
                  : tr('Pas encore de souvenir écrit par cette personne.')),
            for (final answer in memories) MemoryCard(answer: answer, library: library),
            if (all.length > memories.length)
              Center(
                child: OutlinedButton.icon(
                  onPressed: () => setState(() => _limit = all.length),
                  icon: const Icon(Icons.expand_more_rounded),
                  label: Text(tr('Voir tout ({0})', [all.length])),
                ),
              ),
            if (family.members.length > 1) ...[
              OrnamentDivider(label: tr('L\'arbre de la famille'), padding: EdgeInsets.only(top: 26, bottom: 12)),
              _FamilyTree(family: family),
            ],
          ],
        );
      },
    );
  }
}
