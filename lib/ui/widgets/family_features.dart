import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Family;

import '../../core/router/navigation.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../state/providers.dart';
import 'avatars.dart';
import 'book_dialogs.dart';
import 'book_page.dart';
import 'book_rows.dart';
import 'paper.dart';

const roleLabels = {'owner': 'créateur', 'admin': 'administrateur', 'member': 'membre', 'reader': 'lecteur seul'};

/// Poser une question à un proche (B1), ou à soi-même (E3).
Future<void> askQuestionTo(BuildContext context, WidgetRef ref, Person target, {required bool self}) async {
  final values = await showBookTextInput(
    context,
    title: self ? 'Ma propre question' : 'Une question pour ${target.displayName}',
    message: self
        ? 'Un souvenir qui n\'est dans aucun chapitre ? Pose-toi la question : elle rejoindra « Questions sur mesure ».'
        : 'Elle apparaîtra dans son livre, avec ton nom. Tu seras prévenu quand elle y aura répondu.',
    fields: [BookField(label: 'Ta question', hint: self ? 'La fois où…' : 'Comment as-tu rencontré…')],
    confirmLabel: self ? 'Ajouter' : 'Poser la question',
  );
  final text = values?.first.trim() ?? '';
  if (text.isEmpty) return;
  await runBookAction(() async {
    await ref.read(bookActionsProvider).askQuestion(target.id, text);
    return self ? 'Question ajoutée à ton livre.' : 'Question envoyée à ${target.displayName}.';
  });
}

/// Indiquer un lien de parenté (B9).
Future<void> editRelation(BuildContext context, WidgetRef ref, Person other, String? current) async {
  const suggestions = ['Mère', 'Père', 'Fille', 'Fils', 'Grand-mère', 'Grand-père', 'Petite-fille', 'Petit-fils',
    'Sœur', 'Frère', 'Tante', 'Oncle', 'Cousine', 'Cousin', 'Épouse', 'Époux', 'Belle-fille', 'Gendre', 'Amie', 'Ami'];
  final choice = await showBookChoice<String>(
    context,
    title: '${other.displayName}, c\'est ma…',
    selected: current,
    options: [
      for (final s in suggestions) (s, s, null),
      ('__autre', 'Autre…', null),
      if (current != null) ('', 'Retirer', null),
    ],
  );
  if (choice == null || !context.mounted) return;
  var relation = choice;
  if (choice == '__autre') {
    final values = await showBookTextInput(
      context,
      title: 'Lien de parenté',
      fields: [BookField(label: '${other.displayName} est ma / mon…', initialValue: current ?? '')],
      confirmLabel: 'Enregistrer',
    );
    if (values == null) return;
    relation = values.first;
  }
  await runBookAction(() async {
    await ref.read(bookActionsProvider).setRelation(other.id, relation);
    return relation.isEmpty ? 'Lien retiré.' : 'Lien enregistré.';
  });
}

/// Actions sur un membre : rôle, question, parenté, retrait.
Future<void> showMemberActions(BuildContext context, WidgetRef ref, Family family, Person member, Library library) async {
  final me = library.me.id;
  final canManage = family.canManage(me) && member.id != family.ownerId && member.id != me;
  final role = family.roleOf(member.id) ?? 'member';
  final relation = ref.read(socialProvider).valueOrNull?.relationOf(me, member.id);
  final action = await showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    backgroundColor: BookColors.paperLight,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: PersonAvatar(person: member, size: 36),
            title: Text(member.displayName, style: BookText.heading(size: 19)),
            subtitle: Text(roleLabels[role] ?? role, style: BookText.caption(size: 13.5)),
          ),
          ListTile(
            leading: const Icon(Icons.menu_book_outlined),
            title: const Text('Ouvrir son livre'),
            onTap: () => Navigator.pop(context, 'open'),
          ),
          if (member.id != me)
            ListTile(
              leading: const Icon(Icons.forum_outlined),
              title: const Text('Lui poser une question'),
              onTap: () => Navigator.pop(context, 'ask'),
            ),
          if (member.id != me && !member.isManaged)
            ListTile(
              leading: const Icon(Icons.family_restroom_rounded),
              title: Text(relation == null ? 'Indiquer notre lien de parenté' : 'Lien : $relation'),
              onTap: () => Navigator.pop(context, 'relation'),
            ),
          if (canManage)
            ListTile(
              leading: const Icon(Icons.admin_panel_settings_outlined),
              title: const Text('Changer son rôle'),
              onTap: () => Navigator.pop(context, 'role'),
            ),
          if (canManage)
            ListTile(
              leading: const Icon(Icons.person_remove_outlined, color: BookColors.seal),
              title: const Text('Retirer de la famille', style: TextStyle(color: BookColors.seal)),
              onTap: () => Navigator.pop(context, 'remove'),
            ),
          if (canManage)
            ListTile(
              leading: const Icon(Icons.block_rounded, color: BookColors.seal),
              title: const Text('Bannir de la famille', style: TextStyle(color: BookColors.seal)),
              subtitle: const Text('Retrait de la famille, et plus personne ne pourra l\'inviter'),
              onTap: () => Navigator.pop(context, 'ban'),
            ),
        ],
      ),
    ),
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case 'open':
      context.openReader(member.id);
    case 'ask':
      await askQuestionTo(context, ref, member, self: false);
    case 'relation':
      await editRelation(context, ref, member, relation);
    case 'role':
      final next = await showBookChoice<String>(
        context,
        title: 'Rôle de ${member.displayName}',
        selected: role,
        options: const [
          ('admin', 'Administrateur', 'Invite, retire des membres et change les rôles'),
          ('member', 'Membre', 'Lit, écrit et invite'),
          ('reader', 'Lecteur seul', 'Lit et réagit, mais n\'invite personne'),
        ],
      );
      if (next == null || next == role) return;
      await runBookAction(() async {
        await ref.read(bookActionsProvider).setMemberRole(family.id, member.id, next);
        return 'Rôle mis à jour.';
      });
    case 'remove':
      final ok = await showBookConfirm(
        context,
        title: 'Retirer ${member.displayName} ?',
        message: 'Cette personne ne fera plus partie de « ${family.name} ».',
        confirmLabel: 'Retirer',
        destructive: true,
      );
      if (!ok) return;
      await runBookAction(() => ref.read(bookActionsProvider).removeMember(family.id, member.id), successFallback: 'Membre retiré.');
    case 'ban':
      final ok = await showBookConfirm(
        context,
        title: 'Bannir ${member.displayName} ?',
        message: 'Cette personne sera retirée de « ${family.name} » et personne ne pourra plus l\'inviter, '
            'tant que tu ne lèves pas le bannissement.',
        confirmLabel: 'Bannir',
        destructive: true,
      );
      if (!ok) return;
      await runBookAction(() => ref.read(bookActionsProvider).banFromFamily(family.id, memberId: member.id),
          successFallback: 'Bannissement enregistré.');
  }
}

/// Les bannis d'une famille : bannir quelqu'un par e-mail ou code lecteur, ou lever un bannissement.
Future<void> showFamilyBans(BuildContext context, WidgetRef ref, Family family) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: BookColors.paperLight,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (_) => _FamilyBansSheet(family: family),
  );
}

class _FamilyBansSheet extends ConsumerStatefulWidget {
  const _FamilyBansSheet({required this.family});

  final Family family;

  @override
  ConsumerState<_FamilyBansSheet> createState() => _FamilyBansSheetState();
}

class _FamilyBansSheetState extends ConsumerState<_FamilyBansSheet> {
  List<FamilyBan>? _bans;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final bans = await ref.read(apiProvider).getFamilyBans(widget.family.id);
      if (mounted) setState(() => _bans = bans);
    } catch (_) {
      if (mounted) setState(() => _bans = const []);
    }
  }

  Future<void> _ban() async {
    final values = await showBookTextInput(
      context,
      title: 'Bannir quelqu\'un',
      message: 'Son adresse e-mail (celle de son compte Google) ou son code lecteur. '
          'Si cette personne fait partie de la famille, elle en sera retirée, et personne ne pourra plus l\'inviter.',
      fields: const [BookField(label: 'E-mail ou code lecteur', hint: 'Ex. prenom@gmail.com ou K7PM3Q')],
      confirmLabel: 'Bannir',
    );
    final target = values?.first.trim() ?? '';
    if (target.isEmpty) return;
    final ok = await runBookAction(
      () => ref.read(bookActionsProvider).banFromFamily(widget.family.id, target: target),
      successFallback: 'Bannissement enregistré.',
    );
    if (ok) await _load();
  }

  Future<void> _unban(FamilyBan ban) async {
    final ok = await showBookConfirm(
      context,
      title: 'Lever le bannissement ?',
      message: 'On pourra de nouveau inviter ${ban.label} dans « ${widget.family.name} ».',
      confirmLabel: 'Lever',
    );
    if (!ok) return;
    final done = await runBookAction(() async {
      await ref.read(apiProvider).unban(ban.id);
      return 'Bannissement levé.';
    });
    if (done) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final bans = _bans;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
          children: [
            Text('Bannis de « ${widget.family.name} »', style: BookText.heading(size: 21)),
            const SizedBox(height: 10),
            if (bans == null)
              const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
            else if (bans.isEmpty)
              Text('Personne n\'est banni.', style: BookText.caption(size: 15))
            else
              for (final ban in bans)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.block_rounded, color: BookColors.seal),
                  title: Text(ban.label, style: BookText.body(size: 16)),
                  subtitle: ban.createdAt == null
                      ? null
                      : Text('Depuis le ${formatFrenchDate(ban.createdAt)}', style: BookText.caption(size: 13)),
                  trailing: TextButton(onPressed: () => _unban(ban), child: const Text('Lever')),
                ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: _ban,
                style: OutlinedButton.styleFrom(foregroundColor: BookColors.seal),
                icon: const Icon(Icons.block_rounded, size: 19),
                label: const Text('Bannir quelqu\'un'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// La question de la semaine, la même pour toute la famille (D3).
class WeeklyQuestionCard extends StatelessWidget {
  const WeeklyQuestionCard({super.key, required this.family, required this.library});

  final Family family;
  final Library library;

  @override
  Widget build(BuildContext context) {
    final question = library.weeklyQuestion(family.id, DateTime.now());
    if (question == null) return const SizedBox.shrink();
    final ids = library.memberIdsOf(family.id);
    final answered = library.answersFor(question.id).where((a) => ids.contains(a.userId)).toList();
    final mine = library.myAnswerFor(question.id) != null;
    return PaperSheet(
      accent: BookColors.terracotta,
      onTap: () => mine ? context.openQuestion(question.id) : context.openWriter(question.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLabel('Question de la semaine', color: BookColors.terracotta),
          const SizedBox(height: 8),
          Text(question.fullTitle, style: BookText.heading(size: 19)),
          const SizedBox(height: 8),
          Row(
            children: [
              if (answered.isNotEmpty) AvatarStack(people: [for (final a in answered) library.person(a.userId)], size: 24),
              if (answered.isNotEmpty) const SizedBox(width: 8),
              Expanded(
                child: Text(
                  answered.isEmpty
                      ? 'Personne n\'a encore répondu cette semaine. À toi d\'ouvrir le bal !'
                      : mine
                          ? '${answered.length} réponse(s) : va les lire.'
                          : '${answered.length} réponse(s). Réponds pour les découvrir.',
                  style: BookText.caption(size: 14),
                ),
              ),
              Text(mine ? 'Lire' : 'Répondre', style: BookText.label(size: 11, color: BookColors.leather)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Anniversaires à venir dans la famille (D5).
class BirthdaysCard extends ConsumerWidget {
  const BirthdaysCard({super.key, required this.library, this.familyId});

  final Library library;
  final int? familyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids = familyId == null ? null : library.memberIdsOf(familyId!);
    final list = library
        .upcomingBirthdays(DateTime.now(), days: 21)
        .where((b) => b.$1.id != library.me.id && (ids == null || ids.contains(b.$1.id)))
        .toList();
    if (list.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (person, date, left) in list)
            BookTile(
              icon: Icons.cake_outlined,
              title: left == 0 ? 'C\'est l\'anniversaire de ${person.displayName} !' : 'Anniversaire de ${person.displayName}',
              subtitle: left == 0
                  ? 'Pose-lui une question pour l\'occasion'
                  : '${left == 1 ? 'Demain' : 'Dans $left jours'}, le ${formatFrenchDate(date)}',
              onTap: () => askQuestionTo(context, ref, person, self: false),
            ),
        ],
      ),
    );
  }
}

/// Questions que la famille m'a posées et auxquelles je n'ai pas encore répondu (B1).
class PendingQuestionsCard extends StatelessWidget {
  const PendingQuestionsCard({super.key, required this.library});

  final Library library;

  @override
  Widget build(BuildContext context) {
    final pending = library.pendingQuestionsFor(library.me.id);
    if (pending.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: PaperSheet(
        accent: BookColors.rose,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionLabel(pending.length == 1 ? 'Un proche te pose une question' : 'Tes proches te posent ${pending.length} questions',
                color: BookColors.rose),
            const SizedBox(height: 6),
            for (final q in pending.take(3))
              InkWell(
                onTap: () => context.openWriter(q.id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      PersonAvatar(person: library.person(q.askerId!), size: 28),
                      const SizedBox(width: 10),
                      Expanded(child: Text(q.fullTitle, style: BookText.body(size: 15.5))),
                      Text('Répondre', style: BookText.label(size: 11, color: BookColors.leather)),
                    ],
                  ),
                ),
              ),
            if (pending.length > 3)
              TextButton(
                onPressed: () => context.openChapter(Category.customId),
                child: Text('Voir les ${pending.length} questions'),
              ),
          ],
        ),
      ),
    );
  }
}

/// Bandeau de message envoyé depuis la configuration à distance (G2).
class ConfigBanner extends ConsumerWidget {
  const ConfigBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(configProvider).valueOrNull;
    final text = config?.message;
    if (text == null || text.trim().isEmpty) return const SizedBox.shrink();
    final warning = config!.messageLevel == 'warning';
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: (warning ? BookColors.seal : BookColors.sage).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: (warning ? BookColors.seal : BookColors.sage).withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(warning ? Icons.warning_amber_rounded : Icons.campaign_outlined, color: warning ? BookColors.seal : BookColors.sage),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: BookText.body(size: 14.5))),
        ],
      ),
    );
  }
}
