import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Family;

import '../../core/router/navigation.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../state/daily.dart';
import '../../state/providers.dart';
import 'avatars.dart';
import 'book_dialogs.dart';
import 'book_page.dart';
import 'book_rows.dart';
import 'paper.dart';
import '../../core/i18n/i18n.dart';

Map<String, String> get roleLabels => {'owner': tr('créateur'), 'admin': tr('administrateur'), 'member': tr('membre'), 'reader': tr('lecteur seul')};

/// Poser une question à un proche (B1), ou à soi-même (E3).
Future<void> askMyOwnQuestion(BuildContext context, WidgetRef ref, Person me) async {
  final values = await showBookTextInput(
    context,
    title: tr('Ma propre question'),
    message: tr('Un souvenir qui n\'est dans aucun chapitre ? Pose-toi la question : elle rejoindra « Questions sur mesure ».'),
    fields: [BookField(label: tr('Ta question'), hint: tr('La fois où…'))],
    confirmLabel: tr('Ajouter'),
  );
  final text = values?.first.trim() ?? '';
  if (text.isEmpty) return;
  await runBookAction(() async {
    await ref.read(bookActionsProvider).askQuestion(me.id, text);
    return tr('Question ajoutée à ton livre.');
  });
}

/// Poser une question à une, plusieurs ou toutes ses familles : elle arrive dans « La famille demande »
/// de chacun de leurs membres. [familyId] : la famille cochée d'abord (sinon toutes).
Future<void> askFamilyQuestion(BuildContext context, WidgetRef ref, Library library, {int? familyId}) async {
  final families = library.families;
  if (families.isEmpty) {
    showBookToast(tr('Crée ou rejoins une famille pour lui poser une question.'));
    return;
  }
  final result = await showBookTextAndPicks<int>(
    context,
    title: tr('Une question pour la famille'),
    message: tr('Chacun pourra y répondre dans son livre, au chapitre « La famille demande ». Tu seras prévenu des réponses.'),
    field: BookField(label: tr('Ta question'), hint: tr('Quel était le plat préféré de…')),
    options: [for (final f in families) (f.id, f.name)],
    selected: familyId == null ? null : {familyId},
    pickLabel: tr('À QUI ?'),
    allLabel: tr('Toutes mes familles'),
    confirmLabel: tr('Poser la question'),
  );
  if (result == null) return;
  final (text, ids) = result;
  await runBookAction(() async {
    await ref.read(bookActionsProvider).askFamilies(ids, text);
    return ids.length == 1 && families.length > 1
        ? tr('Question posée à « {0} ».', [families.firstWhere((f) => f.id == ids.first).name])
        : (ids.length == 1 ? tr('Question posée à ta famille.') : tr('Question posée à {0} familles.', [ids.length]));
  });
}

/// Indiquer un lien de parenté (B9).
Future<void> editRelation(BuildContext context, WidgetRef ref, Person other, String? current) async {
  final suggestions = [tr('Mère'), tr('Père'), tr('Fille'), tr('Fils'), tr('Grand-mère'), tr('Grand-père'), tr('Petite-fille'), tr('Petit-fils'),
    tr('Sœur'), tr('Frère'), tr('Tante'), tr('Oncle'), tr('Cousine'), tr('Cousin'), tr('Épouse'), tr('Époux'), tr('Belle-fille'), tr('Gendre'), tr('Amie'), tr('Ami')];
  final choice = await showBookChoice<String>(
    context,
    title: tr('{0}, c\'est mon / ma…', [other.displayName]),
    selected: current,
    options: [
      for (final s in suggestions) (s, s, null),
      ('__autre', tr('Autre…'), null),
      if (current != null) ('', tr('Retirer'), null),
    ],
  );
  if (choice == null || !context.mounted) return;
  var relation = choice;
  if (choice == '__autre') {
    final values = await showBookTextInput(
      context,
      title: tr('Lien de parenté'),
      fields: [BookField(label: tr('{0} est mon / ma…', [other.displayName]), initialValue: current ?? '')],
      confirmLabel: tr('Enregistrer'),
    );
    if (values == null) return;
    relation = values.first;
  }
  await runBookAction(() async {
    await ref.read(bookActionsProvider).setRelation(other.id, relation);
    return relation.isEmpty ? tr('Lien retiré.') : tr('Lien enregistré.');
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
            title: Text(tr('Ouvrir son livre')),
            onTap: () => Navigator.pop(context, 'open'),
          ),
          if (member.id != me && !member.isManaged)
            ListTile(
              leading: const Icon(Icons.family_restroom_rounded),
              title: Text(relation == null ? tr('Indiquer notre lien de parenté') : tr('Lien : {0}', [relation])),
              onTap: () => Navigator.pop(context, 'relation'),
            ),
          if (canManage)
            ListTile(
              leading: const Icon(Icons.admin_panel_settings_outlined),
              title: Text(tr('Changer son rôle')),
              onTap: () => Navigator.pop(context, 'role'),
            ),
          if (canManage)
            ListTile(
              leading: const Icon(Icons.person_remove_outlined, color: BookColors.seal),
              title: Text(tr('Retirer de la famille'), style: TextStyle(color: BookColors.seal)),
              onTap: () => Navigator.pop(context, 'remove'),
            ),
        ],
      ),
    ),
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case 'open':
      context.openReader(member.id);
    case 'relation':
      await editRelation(context, ref, member, relation);
    case 'role':
      final next = await showBookChoice<String>(
        context,
        title: tr('Rôle de {0}', [member.displayName]),
        selected: role,
        options: [
          ('admin', tr('Administrateur'), tr('Invite, retire des membres et change les rôles')),
          ('member', tr('Membre'), tr('Lit, écrit et invite')),
          ('reader', tr('Lecteur seul'), tr('Lit et réagit, mais n\'invite personne')),
        ],
      );
      if (next == null || next == role) return;
      await runBookAction(() async {
        await ref.read(bookActionsProvider).setMemberRole(family.id, member.id, next);
        return tr('Rôle mis à jour.');
      });
    case 'remove':
      final ok = await showBookConfirm(
        context,
        title: tr('Retirer {0} ?', [member.displayName]),
        message: tr('Cette personne ne fera plus partie de « {0} ».', [family.name]),
        confirmLabel: tr('Retirer'),
        destructive: true,
      );
      if (!ok) return;
      await runBookAction(() => ref.read(bookActionsProvider).removeMember(family.id, member.id), successFallback: tr('Membre retiré.'));
  }
}

/// La question de la semaine (la même pour tout le monde) et qui l'a déjà racontée dans cette famille.
class WeeklyQuestionCard extends ConsumerWidget {
  const WeeklyQuestionCard({super.key, required this.family, required this.library});

  final Family family;
  final Library library;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final question = ref.watch(dailyPickProvider).valueOrNull?.question;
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
          SectionLabel(tr('Question de la semaine'), color: BookColors.terracotta),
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
                      ? tr('Personne n\'a encore répondu cette semaine. À toi d\'ouvrir le bal !')
                      : mine
                          ? tr('{0} réponse(s) : va les lire.', [answered.length])
                          : tr('{0} réponse(s). Réponds pour les découvrir.', [answered.length]),
                  style: BookText.caption(size: 14),
                ),
              ),
              Text(mine ? tr('Lire') : tr('Répondre'), style: BookText.label(size: 11, color: BookColors.leather)),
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
              title: left == 0 ? tr('C\'est l\'anniversaire de {0} !', [person.displayName]) : tr('Anniversaire de {0}', [person.displayName]),
              subtitle: left == 0
                  ? tr('Un petit mot dans son livre pour l\'occasion ?')
                  : tr('{0}, le {1}', [left == 1 ? tr('Demain') : tr('Dans {0} jours', [left]), formatFrenchDate(date)]),
              onTap: () => context.openReader(person.id),
            ),
        ],
      ),
    );
  }
}

/// Questions posées à mes familles auxquelles je n'ai pas encore répondu.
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
            SectionLabel(pending.length == 1 ? tr('Ta famille te pose une question') : tr('Ta famille te pose {0} questions', [pending.length]),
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
                      Text(tr('Répondre'), style: BookText.label(size: 11, color: BookColors.leather)),
                    ],
                  ),
                ),
              ),
            if (pending.length > 3)
              TextButton(
                onPressed: () => context.openChapter(Category.familyAskId),
                child: Text(tr('Voir les {0} questions', [pending.length])),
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
