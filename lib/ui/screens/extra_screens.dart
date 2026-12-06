import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/router/navigation.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../state/providers.dart';
import '../widgets/avatars.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/book_page.dart';
import '../widgets/book_rows.dart';
import '../widgets/ornaments.dart';
import '../widgets/page_social.dart';
import '../widgets/paper.dart';

// ---------------------------------------------------------------------------
// Corbeille (A5)
// ---------------------------------------------------------------------------

class TrashScreen extends ConsumerWidget {
  const TrashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: AsyncBook<Library>(
        value: ref.watch(libraryProvider),
        backLabel: 'Corbeille',
        builder: (library) => BookPage(
          backLabel: 'Corbeille',
          onRefresh: () => refreshBook(ref),
          children: [
            Text('Les pages effacées restent ici 30 jours, puis disparaissent pour de bon.', style: BookText.caption(size: 15)),
            const SizedBox(height: 16),
            if (library.trash.isEmpty) const EmptyNote('La corbeille est vide.'),
            for (final a in library.trash)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: PaperSheet(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(library.question(a.questionId)?.fullTitle ?? 'Page', style: BookText.heading(size: 18)),
                      const SizedBox(height: 6),
                      Text(a.text, maxLines: 4, overflow: TextOverflow.ellipsis, style: BookText.prose(size: 15)),
                      const SizedBox(height: 6),
                      Text(
                        'Effacée ${relativeFrenchDate(a.deletedAt)} · disparaît le ${formatFrenchDate(a.deletedAt!.add(const Duration(days: 30)))}',
                        style: BookText.caption(size: 12.5),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () async {
                              final ok = await showBookConfirm(
                                context,
                                title: 'Effacer pour de bon ?',
                                message: 'On ne pourra plus la récupérer.',
                                confirmLabel: 'Effacer',
                                destructive: true,
                              );
                              if (!ok) return;
                              await runBookAction(() async {
                                await ref.read(bookActionsProvider).purgeAnswer(a.id);
                                return 'Page effacée pour de bon.';
                              });
                            },
                            child: const Text('Effacer'),
                          ),
                          FilledButton.icon(
                            onPressed: library.myAnswerFor(a.questionId) != null
                                ? null
                                : () => runBookAction(() async {
                                      await ref.read(bookActionsProvider).restoreAnswer(a.id);
                                      return 'Page remise dans le livre.';
                                    }),
                            icon: const Icon(Icons.restore_rounded, size: 18),
                            label: const Text('Récupérer'),
                          ),
                        ],
                      ),
                      if (library.myAnswerFor(a.questionId) != null)
                        Text('Tu as réécrit cette page depuis : elle ne peut pas revenir.', style: BookText.caption(size: 12.5)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Packs thématiques (E2)
// ---------------------------------------------------------------------------

class PacksScreen extends ConsumerWidget {
  const PacksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(configProvider).valueOrNull ?? const AppConfig();
    return Scaffold(
      body: AsyncBook<Library>(
        value: ref.watch(libraryProvider),
        backLabel: 'Packs de questions',
        builder: (library) => BookPage(
          backLabel: 'Packs de questions',
          children: [
            Text('Ajoute des chapitres à ton livre selon ce que tu as envie de raconter. '
                'Tu peux les retirer à tout moment, tes pages restent gardées.', style: BookText.caption(size: 15)),
            const SizedBox(height: 12),
            if (library.packs.isEmpty) const EmptyNote('Aucun pack pour l\'instant.'),
            for (final pack in library.packs)
              BookSwitch(
                title: pack.premium && config.feature('paid') ? '${pack.title} ✦' : pack.title,
                subtitle: pack.description,
                value: library.enabledPacks.contains(pack.id),
                onChanged: (on) => runBookAction(
                  () async {
                    await ref.read(bookActionsProvider).setPack(pack.id, on);
                    return null;
                  },
                  successFallback: on ? 'Chapitre « ${pack.title} » ajouté au sommaire.' : 'Chapitre retiré du sommaire.',
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Liens de lecture (F1)
// ---------------------------------------------------------------------------

final _shareLinksProvider = FutureProvider.autoDispose<List<ShareLink>>((ref) => ref.watch(apiProvider).getShareLinks());

class ShareLinksScreen extends ConsumerWidget {
  const ShareLinksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider).valueOrNull;
    return Scaffold(
      body: AsyncBook<List<ShareLink>>(
        value: ref.watch(_shareLinksProvider),
        backLabel: 'Liens de lecture',
        builder: (links) => BookPage(
          backLabel: 'Liens de lecture',
          onRefresh: () async => ref.invalidate(_shareLinksProvider),
          children: [
            Text(
              'Un lien de lecture ouvre ton livre dans un navigateur, sans installer l\'app. '
              'Les pages privées, scellées ou adressées à une seule personne n\'y apparaissent jamais. '
              'Supprime un lien pour le rendre inutilisable.',
              style: BookText.caption(size: 15),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () async {
                await shareReadingLink(ref);
                ref.invalidate(_shareLinksProvider);
              },
              icon: const Icon(Icons.add_link_rounded),
              label: const Text('Partager tout mon livre'),
            ),
            const SizedBox(height: 10),
            if (links.isEmpty) const EmptyNote('Aucun lien pour l\'instant.'),
            for (final link in links)
              BookTile(
                icon: link.answerId == null ? Icons.menu_book_outlined : Icons.description_outlined,
                title: link.answerId == null
                    ? 'Tout mon livre'
                    : library?.question(library.answers.where((a) => a.id == link.answerId).firstOrNull?.questionId ?? 0)?.fullTitle ??
                        'Une page',
                subtitle: 'Créé ${relativeFrenchDate(link.createdAt)}',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Copier',
                      icon: const Icon(Icons.copy_rounded, size: 20),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: readingLink(link.token)));
                        showBookToast('Lien copié.');
                      },
                    ),
                    IconButton(
                      tooltip: 'Partager',
                      icon: const Icon(Icons.ios_share_rounded, size: 20),
                      onPressed: () => SharePlus.instance.share(ShareParams(text: readingLink(link.token))),
                    ),
                    IconButton(
                      tooltip: 'Supprimer',
                      icon: const Icon(Icons.link_off_rounded, size: 20, color: BookColors.seal),
                      onPressed: () async {
                        final ok = await runBookAction(() async {
                          await ref.read(apiProvider).deleteShareLink(link.token);
                          return 'Lien supprimé : il ne fonctionne plus.';
                        });
                        if (ok) ref.invalidate(_shareLinksProvider);
                      },
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Fil d'activité (B10)
// ---------------------------------------------------------------------------

class ActivityScreen extends ConsumerWidget {
  const ActivityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final capsules = ref.watch(capsulesProvider).valueOrNull ?? const [];
    return Scaffold(
      body: AsyncBook<(Library, List<ActivityEvent>)>(
        value: _combine(ref.watch(libraryProvider), ref.watch(activityProvider)),
        backLabel: 'Quoi de neuf ?',
        builder: (data) {
          final (library, events) = data;
          return BookPage(
            backLabel: 'Quoi de neuf ?',
            onRefresh: () => refreshBook(ref),
            children: [
              Text('Ce qui s\'est passé dans tes familles ces 30 derniers jours.', style: BookText.caption(size: 15)),
              if (capsules.isNotEmpty) ...[
                const OrnamentDivider(label: 'Capsules à venir', padding: EdgeInsets.only(top: 24, bottom: 10)),
                for (final c in capsules)
                  BookTile(
                    icon: Icons.hourglass_top_rounded,
                    title: 'Une capsule de ${library.person(c.authorId).displayName}',
                    subtitle: 'S\'ouvrira le ${formatFrenchDate(c.opensAt)}',
                  ),
              ],
              const OrnamentDivider(label: 'Récemment', padding: EdgeInsets.only(top: 24, bottom: 10)),
              if (events.isEmpty) const EmptyNote('Rien de neuf pour l\'instant. Pose une question à un proche pour lancer la conversation !'),
              for (final e in events) ActivityTile(event: e, library: library),
            ],
          );
        },
      ),
    );
  }

  static AsyncValue<(A, B)> _combine<A, B>(AsyncValue<A> a, AsyncValue<B> b) {
    if (a.hasValue && b.hasValue) return AsyncData((a.value as A, b.value as B));
    if (a.hasError) return AsyncError(a.error!, a.stackTrace ?? StackTrace.current);
    if (b.hasError) return AsyncError(b.error!, b.stackTrace ?? StackTrace.current);
    return const AsyncLoading();
  }
}

class ActivityTile extends StatelessWidget {
  const ActivityTile({super.key, required this.event, required this.library});

  final ActivityEvent event;
  final Library library;

  @override
  Widget build(BuildContext context) {
    final who = library.person(event.actorId);
    final question = event.questionId == null ? null : library.question(event.questionId!);
    final (icon, text) = switch (event.kind) {
      'page' => (Icons.edit_note_rounded, '${who.displayName} a écrit « ${question?.shortTitle ?? 'une page'} »'),
      'reaction' => (Icons.favorite_outline_rounded,
          '${who.displayName} a réagi ${ReactionKind.fromName(event.detail)?.emoji ?? ''} à ta page « ${question?.shortTitle ?? ''} »'),
      'comment' => (Icons.sticky_note_2_outlined, '${who.displayName} : « ${event.detail ?? ''} »'),
      'version' => (Icons.record_voice_over_outlined, '${who.displayName} a raconté sa version de « ${question?.shortTitle ?? ''} »'),
      'question' => (Icons.forum_outlined, '${who.displayName} te demande : « ${event.detail ?? ''} »'),
      'answered' => (Icons.mark_chat_read_outlined, '${who.displayName} a répondu à ta question « ${event.detail ?? ''} »'),
      'mention' => (Icons.person_pin_outlined, '${who.displayName} parle de toi dans « ${question?.shortTitle ?? 'une page'} »'),
      'capsule' => (Icons.hourglass_bottom_rounded, 'La capsule de ${who.displayName} vient de s\'ouvrir'),
      'invitation' => (Icons.mail_outline_rounded, '${who.displayName} t\'invite dans une famille'),
      _ => (Icons.circle_outlined, who.displayName),
    };
    return InkWell(
      onTap: event.questionId != null
          ? () => context.openQuestion(event.questionId!)
          : event.kind == 'invitation'
              ? () => context.go('/familles')
              : null,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: BookColors.line, width: 0.8))),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                PersonAvatar(person: who, size: 34),
                Positioned(
                  right: -4,
                  bottom: -4,
                  child: CircleAvatar(radius: 10, backgroundColor: BookColors.paperLight, child: Icon(icon, size: 13, color: BookColors.leather)),
                ),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(text, style: BookText.body(size: 15)),
                  Text(relativeFrenchDate(event.createdAt), style: BookText.caption(size: 12.5)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Livre d'un proche sans compte (B8)
// ---------------------------------------------------------------------------

class ManagedBookScreen extends ConsumerWidget {
  const ManagedBookScreen({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: AsyncBook<Library>(
        value: ref.watch(managedLibraryProvider(userId)),
        backLabel: 'Livre',
        builder: (library) {
          final person = library.me;
          final family = library.family(person.managedFamilyId ?? -1);
          final canManage = family?.canManage(ref.read(sessionProvider).valueOrNull?.id ?? '') ?? false;
          return BookPage(
            backLabel: 'Le livre de ${person.displayName}',
            onRefresh: () => refreshBook(ref),
            children: [
              Text(
                'Ce livre n\'a pas de compte : les membres de ${family?.name ?? 'la famille'} l\'écrivent ensemble, '
                'pour raconter la vie de ${person.displayName}.',
                style: BookText.caption(size: 15),
              ),
              const SizedBox(height: 6),
              Text('${library.myPagesCount} page(s) écrite(s)', style: BookText.label(size: 12, color: BookColors.leather)),
              Wrap(
                spacing: 6,
                children: [
                  TextButton.icon(
                    onPressed: () async {
                      final values = await showBookTextInput(
                        context,
                        title: 'Nom dans le livre',
                        fields: [
                          BookField(label: 'Prénom', initialValue: person.firstname),
                          BookField(label: 'Nom', initialValue: person.lastname, optional: true),
                        ],
                        confirmLabel: 'Enregistrer',
                      );
                      if (values == null) return;
                      await runBookAction(() => ref.read(bookActionsProvider).rename(values[0], values[1], forUser: userId),
                          successFallback: 'Nom mis à jour.');
                    },
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Renommer'),
                  ),
                  if (canManage)
                    TextButton.icon(
                      onPressed: () async {
                        final ok = await showBookConfirm(
                          context,
                          title: 'Supprimer ce livre ?',
                          message: 'Toutes les pages écrites pour ${person.displayName} seront effacées.',
                          confirmLabel: 'Supprimer',
                          destructive: true,
                        );
                        if (!ok) return;
                        final done = await runBookAction(() async {
                          await ref.read(bookActionsProvider).deleteManagedBook(userId);
                          return 'Livre supprimé.';
                        });
                        if (done && context.mounted) context.pop();
                      },
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Supprimer'),
                    ),
                ],
              ),
              for (final category in library.categories) ...[
                OrnamentDivider(label: category.title, padding: const EdgeInsets.only(top: 22, bottom: 8)),
                for (final q in library.questionsOf(category.id))
                  BookTile(
                    icon: library.isWrittenByMe(q.id) ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                    title: q.fullTitle,
                    subtitle: library.myAnswerFor(q.id)?.text,
                    onTap: () => context.push('/ecrire/${q.id}?pour=$userId'),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}
