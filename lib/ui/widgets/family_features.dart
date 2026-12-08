import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Family;
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api/api_exception.dart';
import '../../core/router/navigation.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../data/rmth_api.dart' show FamilyPreview, RmthApi;
import '../../state/providers.dart';
import 'avatars.dart';
import 'book_dialogs.dart';
import 'book_page.dart';
import 'book_rows.dart';
import 'paper.dart';
import '../../core/router/routes.dart';

/// Préfixe des QR codes de famille (les cartes de lecteur n'en ont pas).
const familyQrPrefix = 'RMTH-FAMILLE:';

const roleLabels = {'owner': 'créateur', 'admin': 'administrateur', 'member': 'membre', 'reader': 'lecteur seul'};

/// Code de famille (B4) : à partager par message ou à faire scanner.
Future<void> showFamilyCode(BuildContext context, WidgetRef ref, Family family) async {
  String code;
  try {
    code = await ref.read(apiProvider).familyCode(family.id);
  } catch (e) {
    await runBookAction(() => Future.error(e));
    return;
  }
  if (!context.mounted) return;
  // Un vrai lien (https) : les messageries le rendent cliquable ; il ouvre l'app sur « Rejoindre »,
  // ou la page de téléchargement si elle n'est pas encore installée.
  final link = RmthApi.invitationLink(code);
  final message = 'Rejoins « ${family.name} » dans Raconte Moi Ton Histoire ! Touche ce lien : $link\n\n'
      'Ou, dans l\'app, onglet Familles › Rejoindre avec un code : $code';
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: BookColors.paperLight,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 18, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Code de « ${family.name} »', style: BookText.heading(size: 21)),
            const SizedBox(height: 6),
            Text('Valable 30 jours. Toute personne qui le saisit rejoint la famille.',
                textAlign: TextAlign.center, style: BookText.caption(size: 14)),
            const SizedBox(height: 16),
            QrImageView(data: '$familyQrPrefix$code', size: 170, backgroundColor: Colors.white),
            const SizedBox(height: 12),
            SelectableText(code, style: BookText.number(size: 32, color: BookColors.leather).copyWith(letterSpacing: 4)),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: code));
                    showBookToast('Code copié.');
                  },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('Copier'),
                ),
                const SizedBox(width: 10),
                FilledButton.icon(
                  onPressed: () => SharePlus.instance.share(ShareParams(text: message)),
                  icon: const Icon(Icons.ios_share_rounded, size: 18),
                  label: const Text('Envoyer'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// Rejoindre une famille : saisir le code, ou le scanner.
Future<void> joinFamilyWithCode(BuildContext context, WidgetRef ref, {String? code}) async {
  var value = code;
  if (value == null) {
    final how = await showBookChoice<String>(
      context,
      title: 'Rejoindre une famille',
      options: const [
        ('type', 'Saisir le code reçu', 'Un code de 8 caractères'),
        ('scan', 'Scanner le QR code de la famille', 'Affiché sur le téléphone d\'un membre'),
      ],
    );
    if (how == null || !context.mounted) return;
    if (how == 'scan') {
      value = await context.push<String>(Routes.scanner);
      if (value == null || !context.mounted) return;
    }
  }
  if (value == null) {
    final values = await showBookTextInput(
      context,
      title: 'Rejoindre une famille',
      message: 'Saisis le code de 8 caractères qu\'un proche t\'a envoyé.',
      fields: const [BookField(label: 'Code de la famille', hint: 'Ex. K7PM3QXA')],
      confirmLabel: 'Rejoindre',
    );
    value = values?.first;
  }
  final clean = (value ?? '').replaceAll(familyQrPrefix, '').replaceAll(' ', '').toUpperCase();
  if (clean.isEmpty) return;
  // Avant d'entrer : quelle famille, qui y est, et ce qu'elle pourra lire.
  FamilyPreview? preview;
  final found = await runBookAction(() async {
    preview = await ref.read(apiProvider).familyPreview(clean);
    if (preview == null) {
      throw ApiException.rejected(userMessage: 'Ce code de famille n\'existe pas ou n\'est plus valable.');
    }
    if (preview!.alreadyMember) throw ApiException.rejected(userMessage: 'Tu fais déjà partie de cette famille.');
    return null;
  });
  if (!found || preview == null || !context.mounted) return;
  final p = preview!;
  final who = p.members.isEmpty
      ? ''
      : p.members.length <= 6
          ? 'Membres : ${p.members.join(', ')}.\n\n'
          : 'Membres : ${p.members.take(6).join(', ')} et ${p.members.length - 6} autres.\n\n';
  final pages = p.sharedPages == 0
      ? 'Tes pages partagées avec toutes tes familles lui seront visibles.'
      : p.sharedPages == 1
          ? 'Ta page partagée avec toutes tes familles lui sera visible.'
          : 'Tes ${p.sharedPages} pages partagées avec toutes tes familles lui seront visibles.';
  final go = await showBookConfirm(
    context,
    title: 'Rejoindre « ${p.name} » ?',
    message: '$who$pages Ne rejoins que la famille d\'une personne que tu connais.',
    confirmLabel: 'Rejoindre',
  );
  if (!go || !context.mounted) return;
  int? familyId;
  final ok = await runBookAction(() async {
    familyId = await ref.read(bookActionsProvider).joinWithCode(clean);
    return 'Bienvenue dans la famille !';
  });
  if (ok && familyId != null && context.mounted) context.go(Routes.familyInTab(familyId!));
}

/// Écran ouvert par le lien d'invitation (https, qui redirige vers rmth://app/rejoindre/CODE).
class JoinFamilyScreen extends ConsumerStatefulWidget {
  const JoinFamilyScreen({super.key, required this.code});

  final String code;

  @override
  ConsumerState<JoinFamilyScreen> createState() => _JoinFamilyScreenState();
}

class _JoinFamilyScreenState extends ConsumerState<JoinFamilyScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: BookPage(
        backLabel: 'Rejoindre une famille',
        children: [
          const SizedBox(height: 30),
          Text('Une famille t\'attend', textAlign: TextAlign.center, style: BookText.display(size: 28)),
          const SizedBox(height: 10),
          Text('Code : ${widget.code}', textAlign: TextAlign.center, style: BookText.caption(size: 16)),
          const SizedBox(height: 24),
          Center(
            child: FilledButton.icon(
              onPressed: () => joinFamilyWithCode(context, ref, code: widget.code),
              icon: const Icon(Icons.group_add_outlined),
              label: const Text('Rejoindre'),
            ),
          ),
        ],
      ),
    );
  }
}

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
