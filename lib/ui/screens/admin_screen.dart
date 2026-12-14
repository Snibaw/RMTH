import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/app_log.dart';
import '../../core/utils/formatters.dart';
import '../../data/rmth_api.dart';
import '../../state/providers.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/book_page.dart';
import '../widgets/ornaments.dart';

final _reportsProvider = FutureProvider.autoDispose<List<AdminReport>>((ref) => ref.watch(apiProvider).adminReports());
final _crashesProvider = FutureProvider.autoDispose<List<CrashReport>>((ref) => ref.watch(apiProvider).adminCrashes());
final _statsProvider = FutureProvider.autoDispose<AdminStats>((ref) => ref.watch(apiProvider).adminStats());
final _usageProvider = FutureProvider.autoDispose<List<AccountUsage>>((ref) => ref.watch(apiProvider).adminUsage());
final _feedbackProvider =
    FutureProvider.autoDispose<List<FeedbackMessage>>((ref) => ref.watch(apiProvider).adminFeedback());
final _alertsProvider = FutureProvider.autoDispose<List<SecurityAlert>>((ref) => ref.watch(apiProvider).adminAlerts());
final _suggestionsProvider =
    FutureProvider.autoDispose<List<QuestionSuggestion>>((ref) => ref.watch(apiProvider).adminSuggestions());
final _bannedProvider = FutureProvider.autoDispose<List<BannedAccount>>((ref) => ref.watch(apiProvider).adminBanned());

final _leaderboardProvider = FutureProvider.autoDispose
    .family<List<LeaderboardEntry>, bool>((ref, week) => ref.watch(apiProvider).adminLeaderboard(week: week));

/// Les sous-pages de l'administration (une par carte du sommaire).
enum AdminSection {
  reports('signalements', 'Signalements', Icons.flag_outlined),
  questions('questions', 'Questions', Icons.help_outline_rounded),
  accounts('comptes', 'Comptes', Icons.people_outline_rounded),
  leaderboard('classement', 'Classement', Icons.emoji_events_outlined),
  feedback('messages', 'Idées et soucis', Icons.mail_outline_rounded),
  technical('technique', 'Technique', Icons.build_outlined);

  const AdminSection(this.slug, this.title, this.icon);

  final String slug;
  final String title;
  final IconData icon;

  static AdminSection? fromSlug(String? slug) {
    for (final s in values) {
      if (s.slug == slug) return s;
    }
    return null;
  }
}

const _notAdmin = Scaffold(
    body: BookPage(backLabel: 'Administration', children: [EmptyNote('Cette page est réservée à l\'administrateur.')]));

void _refreshAll(WidgetRef ref) {
  ref.invalidate(_reportsProvider);
  ref.invalidate(_crashesProvider);
  ref.invalidate(_statsProvider);
  ref.invalidate(_alertsProvider);
  ref.invalidate(_feedbackProvider);
  ref.invalidate(_usageProvider);
  ref.invalidate(_suggestionsProvider);
  ref.invalidate(_bannedProvider);
  ref.invalidate(_leaderboardProvider);
}

/// Sommaire de l'administrateur (Snibaw) : une carte par sous-page, avec un compteur
/// quand quelque chose attend.
class AdminScreen extends ConsumerWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(isAppAdminProvider).valueOrNull ?? false;
    if (!isAdmin) return _notAdmin;
    final reports = ref.watch(_reportsProvider).valueOrNull ?? const <AdminReport>[];
    final crashes = ref.watch(_crashesProvider).valueOrNull ?? const <CrashReport>[];
    final stats = ref.watch(_statsProvider).valueOrNull;
    final alerts = ref.watch(_alertsProvider).valueOrNull ?? const <SecurityAlert>[];
    final feedback = ref.watch(_feedbackProvider).valueOrNull ?? const <FeedbackMessage>[];
    final suggestions = ref.watch(_suggestionsProvider).valueOrNull ?? const <QuestionSuggestion>[];
    final banned = ref.watch(_bannedProvider).valueOrNull ?? const <BannedAccount>[];
    final week = ref.watch(_leaderboardProvider(true)).valueOrNull ?? const <LeaderboardEntry>[];

    final openReports = reports.where((r) => r.isOpen).length;
    final pending = suggestions.where((s) => s.status == 'pending').length;
    final queue = suggestions.where((s) => s.status == 'accepted').length;

    String subtitle(AdminSection s) => switch (s) {
          AdminSection.reports =>
            openReports == 0 ? 'Rien à traiter' : '${pluralize(openReports, 'signalement')} à traiter',
          AdminSection.questions =>
            '${pluralize(pending, 'proposition')} en attente · ${pluralize(queue, 'question')} dans la file',
          AdminSection.accounts =>
            '${pluralize(alerts.length, 'alerte')} · ${pluralize(banned.length, 'compte banni', 'comptes bannis')}',
          AdminSection.leaderboard => week.isEmpty
              ? 'Top 10 de tous les temps et de la semaine'
              : 'En tête cette semaine : ${week.first.who} (${week.first.answers})',
          AdminSection.feedback => feedback.isEmpty ? 'Aucun message' : pluralize(feedback.length, 'message'),
          AdminSection.technical => stats == null
              ? 'Stockage, plantages, journal'
              : '${(stats.usedShare * 100).toStringAsFixed(0)} % du stockage · ${pluralize(crashes.length, 'plantage')}',
        };

    int badge(AdminSection s) => switch (s) {
          AdminSection.reports => openReports,
          AdminSection.questions => pending,
          AdminSection.feedback => feedback.length,
          AdminSection.technical => crashes.length,
          _ => 0,
        };

    bool warn(AdminSection s) => s == AdminSection.technical && stats != null && stats.usedShare >= 0.8;

    return Scaffold(
      body: BookPage(
        backLabel: 'Administration',
        onRefresh: () async => _refreshAll(ref),
        children: [
          for (final s in AdminSection.values)
            _SectionCard(
              section: s,
              subtitle: subtitle(s),
              badge: badge(s),
              warn: warn(s),
              onTap: () => context.push('${Routes.reports}/${s.slug}'),
            ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard(
      {required this.section, required this.subtitle, required this.badge, required this.onTap, this.warn = false});

  final AdminSection section;
  final String subtitle;
  final int badge;
  final bool warn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: BookColors.paperLight,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: warn ? BookColors.seal : BookColors.line, width: warn ? 1.6 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Row(
              children: [
                Icon(section.icon, color: BookColors.leather),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(section.title, style: BookText.heading(size: 18)),
                      const SizedBox(height: 2),
                      Text(subtitle, style: BookText.caption(size: 13.5)),
                    ],
                  ),
                ),
                if (badge > 0)
                  Container(
                    margin: const EdgeInsets.only(left: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(color: BookColors.seal, borderRadius: BorderRadius.circular(20)),
                    child: Text('$badge',
                        style: BookText.body(size: 13.5, color: Colors.white).copyWith(fontWeight: FontWeight.w700)),
                  ),
                const Icon(Icons.chevron_right_rounded, color: BookColors.inkFaint),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Une sous-page de l'administration.
class AdminSectionScreen extends ConsumerWidget {
  const AdminSectionScreen({super.key, required this.section});

  final AdminSection section;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(isAppAdminProvider).valueOrNull ?? false;
    if (!isAdmin) return _notAdmin;
    final children = switch (section) {
      AdminSection.reports => _reportsSection(context, ref),
      AdminSection.questions => _questionsSection(context, ref),
      AdminSection.accounts => _accountsSection(context, ref),
      AdminSection.leaderboard => const [_Leaderboard()],
      AdminSection.feedback => _feedbackSection(context, ref),
      AdminSection.technical => _technicalSection(context, ref),
    };
    return Scaffold(
      body: BookPage(
        backLabel: section.title,
        onRefresh: () async => _refreshAll(ref),
        children: [...children, const SizedBox(height: 40)],
      ),
    );
  }

  List<Widget> _reportsSection(BuildContext context, WidgetRef ref) {
    final reports = ref.watch(_reportsProvider);
    final open = reports.valueOrNull?.where((r) => r.isOpen).toList() ?? const <AdminReport>[];
    final handled = reports.valueOrNull?.where((r) => !r.isOpen).toList() ?? const <AdminReport>[];
    Future<void> refresh() async => _refreshAll(ref);
    return [
      const OrnamentDivider(label: 'À traiter', padding: EdgeInsets.only(top: 6, bottom: 10)),
      if (reports.isLoading && !reports.hasValue) const PseudoTextLoader(lines: 4),
      if (reports.hasError) EmptyNote(describeErrorText(reports.error)),
      if (reports.hasValue && open.isEmpty) const EmptyNote('Aucun signalement en attente.'),
      for (final r in open) _ReportCard(report: r, onDone: refresh),
      if (handled.isNotEmpty) ...[
        const OrnamentDivider(label: 'Déjà traités', padding: EdgeInsets.only(top: 22, bottom: 10)),
        for (final r in handled.take(20)) _ReportCard(report: r, onDone: refresh),
      ],
    ];
  }

  List<Widget> _questionsSection(BuildContext context, WidgetRef ref) {
    final suggestions = ref.watch(_suggestionsProvider);
    final pending =
        suggestions.valueOrNull?.where((s) => s.status == 'pending').toList() ?? const <QuestionSuggestion>[];
    final queue =
        suggestions.valueOrNull?.where((s) => s.status == 'accepted').toList() ?? const <QuestionSuggestion>[];
    final published =
        suggestions.valueOrNull?.where((s) => s.status == 'published').toList() ?? const <QuestionSuggestion>[];

    Future<void> decide(QuestionSuggestion s, {required bool accept}) async {
      String? text;
      if (accept) {
        final values = await showBookTextInput(
          context,
          title: 'Accepter cette question',
          message: 'Corrige-la si besoin : elle rejoindra la file des questions de la semaine.',
          fields: [BookField(label: 'Question', initialValue: s.text)],
          confirmLabel: 'Accepter',
        );
        if (values == null) return;
        text = values.first.trim();
      }
      await runBookAction(() async {
        await ref.read(apiProvider).adminDecideSuggestion(s.id, accept: accept, text: text);
        ref.invalidate(_suggestionsProvider);
        return accept ? 'Ajoutée à la file.' : (s.status == 'accepted' ? 'Retirée de la file.' : 'Question refusée.');
      });
    }

    return [
      const OrnamentDivider(label: 'Questions proposées', padding: EdgeInsets.only(top: 6, bottom: 10)),
      if (suggestions.hasError) EmptyNote(describeErrorText(suggestions.error)),
      if (suggestions.hasValue && pending.isEmpty) const EmptyNote('Aucune question en attente.'),
      for (final s in pending)
        _SuggestionTile(
          suggestion: s,
          onAccept: () => decide(s, accept: true),
          onRefuse: () => decide(s, accept: false),
        ),
      OrnamentDivider(
        label: 'File des questions de la semaine (${queue.length})',
        padding: const EdgeInsets.only(top: 22, bottom: 10),
      ),
      if (suggestions.hasValue && queue.isEmpty)
        const EmptyNote('File vide : chaque lundi, une question existante sera tirée au hasard.'),
      for (final s in queue) _SuggestionTile(suggestion: s, onRefuse: () => decide(s, accept: false)),
      if (published.isNotEmpty) ...[
        const OrnamentDivider(label: 'Déjà publiées', padding: EdgeInsets.only(top: 22, bottom: 10)),
        for (final s in published.take(10)) _SuggestionTile(suggestion: s),
      ],
    ];
  }

  List<Widget> _accountsSection(BuildContext context, WidgetRef ref) {
    final usage = ref.watch(_usageProvider).valueOrNull ?? const <AccountUsage>[];
    final alerts = ref.watch(_alertsProvider).valueOrNull ?? const <SecurityAlert>[];
    final banned = ref.watch(_bannedProvider);

    Future<void> ban() async {
      final values = await showBookTextInput(
        context,
        title: 'Bannir un compte',
        message: 'Son e-mail (celui de son compte Google) ou son code lecteur. Il n\'aura plus accès à rien '
            'dans l\'app ni sur le site, jusqu\'à ce que tu le débannisses.',
        fields: const [BookField(label: 'E-mail ou code lecteur', hint: 'Ex. prenom@gmail.com ou K7PM3Q')],
        confirmLabel: 'Bannir',
      );
      final target = values?.first.trim() ?? '';
      if (target.isEmpty || !context.mounted) return;
      final sure = await showBookConfirm(
        context,
        title: 'Bannir « $target » ?',
        message: 'Le compte ne pourra plus rien lire ni écrire.',
        confirmLabel: 'Bannir',
        destructive: true,
      );
      if (!sure) return;
      await runBookAction(() async {
        final message = await ref.read(apiProvider).adminBan(target);
        ref.invalidate(_bannedProvider);
        ref.invalidate(_leaderboardProvider);
        return message;
      });
    }

    return [
      if (alerts.isNotEmpty) ...[
        const OrnamentDivider(label: 'Alertes de sécurité', padding: EdgeInsets.only(top: 6, bottom: 10)),
        for (final alert in alerts.take(20))
          _AlertTile(
            alert: alert,
            onUnblock: () => runBookAction(() async {
              await ref.read(apiProvider).adminUnblock(alert.userId);
              ref.invalidate(_alertsProvider);
              return 'Compte débloqué.';
            }),
          ),
      ],
      OrnamentDivider(label: 'Comptes bannis', padding: EdgeInsets.only(top: alerts.isEmpty ? 6 : 22, bottom: 10)),
      if (banned.hasError) EmptyNote(describeErrorText(banned.error)),
      if (banned.hasValue && banned.value!.isEmpty) const EmptyNote('Aucun compte banni.'),
      for (final b in banned.valueOrNull ?? const <BannedAccount>[])
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.block_rounded, color: BookColors.seal),
          title: Text(b.label, style: BookText.body(size: 15.5)),
          subtitle: Text('Depuis le ${formatFrenchDateTime(b.createdAt)}', style: BookText.caption(size: 13)),
          trailing: TextButton(
            onPressed: () => runBookAction(() async {
              await ref.read(apiProvider).adminUnban(b.id);
              ref.invalidate(_bannedProvider);
              ref.invalidate(_leaderboardProvider);
              return 'Compte débanni.';
            }),
            child: const Text('Débannir'),
          ),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: ban,
          style: OutlinedButton.styleFrom(foregroundColor: BookColors.seal),
          icon: const Icon(Icons.block_rounded, size: 18),
          label: const Text('Bannir un compte'),
        ),
      ),
      if (usage.isNotEmpty) ...[
        const OrnamentDivider(label: 'Place par compte', padding: EdgeInsets.only(top: 22, bottom: 10)),
        for (final u in usage)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(child: Text(u.who, style: BookText.body(size: 15))),
                Text(
                  u.unlimited
                      ? '${MediaSpace.mb(u.usedBytes)} · sans limite'
                      : '${MediaSpace.mb(u.usedBytes)} / ${MediaSpace.mb(u.limitBytes)}',
                  style: BookText.body(
                      size: 15, color: !u.unlimited && u.usedBytes >= u.limitBytes ? BookColors.seal : BookColors.ink),
                ),
              ],
            ),
          ),
      ],
    ];
  }

  List<Widget> _feedbackSection(BuildContext context, WidgetRef ref) {
    final feedback = ref.watch(_feedbackProvider);
    return [
      if (feedback.isLoading && !feedback.hasValue) const PseudoTextLoader(lines: 4),
      if (feedback.hasError) EmptyNote(describeErrorText(feedback.error)),
      if (feedback.hasValue && feedback.value!.isEmpty) const EmptyNote('Aucun message reçu.'),
      for (final f in feedback.valueOrNull ?? const <FeedbackMessage>[])
        _FeedbackTile(
          message: f,
          onDelete: () => runBookAction(() async {
            await ref.read(apiProvider).deleteFeedback(f.id);
            ref.invalidate(_feedbackProvider);
            return 'Message effacé.';
          }),
        ),
    ];
  }

  List<Widget> _technicalSection(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(_statsProvider).valueOrNull;
    final crashes = ref.watch(_crashesProvider);
    return [
      if (stats != null) _StorageCard(stats: stats),
      const OrnamentDivider(label: 'Plantages', padding: EdgeInsets.only(top: 22, bottom: 10)),
      if (crashes.hasValue && crashes.value!.isEmpty) const EmptyNote('Aucun plantage remonté.'),
      for (final c in crashes.valueOrNull ?? const <CrashReport>[]) _CrashTile(crash: c),
      if ((crashes.valueOrNull ?? const []).isNotEmpty)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () async {
              final ok = await showBookConfirm(
                context,
                title: 'Vider les plantages ?',
                message: 'La liste des plantages remontés sera effacée.',
                confirmLabel: 'Vider',
                destructive: true,
              );
              if (!ok) return;
              await runBookAction(() async {
                await ref.read(apiProvider).clearCrashes();
                ref.invalidate(_crashesProvider);
                ref.invalidate(_statsProvider);
                return 'Liste vidée.';
              });
            },
            icon: const Icon(Icons.cleaning_services_outlined, size: 18),
            label: const Text('Vider la liste'),
          ),
        ),
      const OrnamentDivider(label: 'Journal de ce téléphone', padding: EdgeInsets.only(top: 22, bottom: 10)),
      if (AppLog.entries.isEmpty) const EmptyNote('Aucune erreur depuis l\'ouverture de l\'app.'),
      for (final e in AppLog.entries.take(30))
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            '${e.at.hour.toString().padLeft(2, '0')}:${e.at.minute.toString().padLeft(2, '0')} · ${e.where}\n${e.message}',
            style: BookText.caption(size: 13),
          ),
        ),
    ];
  }
}

/// Classement : top 10 de tous les temps et de la semaine (lundi-dimanche, heure de Paris),
/// selon le nombre de réponses écrites. Comptes démo et bannis exclus.
class _Leaderboard extends ConsumerStatefulWidget {
  const _Leaderboard();

  @override
  ConsumerState<_Leaderboard> createState() => _LeaderboardState();
}

class _LeaderboardState extends ConsumerState<_Leaderboard> {
  bool _week = false;

  @override
  Widget build(BuildContext context) {
    final board = ref.watch(_leaderboardProvider(_week));
    final entries = board.valueOrNull ?? const <LeaderboardEntry>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('De tous les temps')),
            ButtonSegment(value: true, label: Text('Cette semaine')),
          ],
          selected: {_week},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _week = s.first),
        ),
        const SizedBox(height: 8),
        Text(
          _week
              ? 'Réponses écrites depuis lundi 0 h (heure de Paris).'
              : 'Toutes les réponses écrites. Les comptes démo et bannis ne comptent pas.',
          style: BookText.caption(size: 13),
        ),
        const SizedBox(height: 14),
        if (board.isLoading && !board.hasValue) const PseudoTextLoader(lines: 5),
        if (board.hasError) EmptyNote(describeErrorText(board.error)),
        if (board.hasValue && entries.isEmpty)
          EmptyNote(_week ? 'Personne n\'a encore écrit cette semaine.' : 'Aucune réponse pour l\'instant.'),
        for (var i = 0; i < entries.length; i++) _LeaderRow(rank: i + 1, entry: entries[i]),
      ],
    );
  }
}

class _LeaderRow extends StatelessWidget {
  const _LeaderRow({required this.rank, required this.entry});

  final int rank;
  final LeaderboardEntry entry;

  @override
  Widget build(BuildContext context) {
    final medal = switch (rank) { 1 => BookColors.gold, 2 => BookColors.slate, 3 => BookColors.leather, _ => null };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: medal ?? BookColors.paperLight,
              border: Border.all(color: medal ?? BookColors.line),
            ),
            child: Text('$rank',
                style: BookText.body(size: 15, color: medal == null ? BookColors.inkSoft : Colors.white)
                    .copyWith(fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(entry.who, style: BookText.body(size: 16))),
          Text(pluralize(entry.answers, 'réponse'), style: BookText.body(size: 15, color: BookColors.inkSoft)),
        ],
      ),
    );
  }
}

String describeErrorText(Object? error) =>
    error == null ? '' : 'Impossible de charger la liste. Tire la page pour réessayer.';

class _StorageCard extends StatelessWidget {
  const _StorageCard({required this.stats});

  final AdminStats stats;

  @override
  Widget build(BuildContext context) {
    final share = stats.usedShare.clamp(0.0, 1.0);
    final alert = stats.usedShare >= 0.8;
    final color = alert ? BookColors.seal : BookColors.sage;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: BookColors.paperLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: alert ? BookColors.seal : BookColors.line, width: alert ? 1.6 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.cloud_outlined, color: BookColors.deepen(color, 0.2)),
              const SizedBox(width: 8),
              Expanded(child: Text('Photos et voix sur le serveur', style: BookText.heading(size: 18))),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: share, minHeight: 10, color: color, backgroundColor: BookColors.line),
          ),
          const SizedBox(height: 8),
          Text(
            '${MediaSpace.mb(stats.usedBytes)} sur 1 024 Mo (${(stats.usedShare * 100).toStringAsFixed(1)} %) · ${pluralize(stats.files, 'fichier')}',
            style: BookText.body(size: 15),
          ),
          if (alert)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Attention : plus de 80 % de l\'offre gratuite est utilisée.',
                style: BookText.body(size: 14.5, color: BookColors.seal).copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          const SizedBox(height: 6),
          if (stats.dbBytes > 0)
            Text(
              'Base de données : ${MediaSpace.mb(stats.dbBytes)} sur 500 Mo',
              style: BookText.body(
                  size: 14.5, color: stats.dbBytes >= AdminStats.freeDbBytes * 0.8 ? BookColors.seal : BookColors.ink),
            ),
          Text(
            '${pluralize(stats.openReports, 'signalement')} à traiter · ${pluralize(stats.crashesThisWeek, 'plantage')} cette semaine',
            style: BookText.caption(size: 13.5),
          ),
        ],
      ),
    );
  }
}

class _ReportCard extends ConsumerWidget {
  const _ReportCard({required this.report, required this.onDone});

  final AdminReport report;
  final Future<void> Function() onDone;

  Future<void> _handle(WidgetRef ref, {required bool remove}) async {
    final ok = await runBookAction(() async {
      await ref.read(apiProvider).handleReport(report.id, remove: remove);
      ref.invalidate(socialProvider);
      return remove ? 'Le mot a été retiré.' : 'Signalement ignoré.';
    });
    if (ok) await onDone();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = switch (report.status) {
      'removed' => 'Mot retiré',
      'ignored' => 'Ignoré',
      _ => null,
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
      decoration: BoxDecoration(
        color: report.isOpen ? const Color(0xFFFFF4B8) : BookColors.paperLight,
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 3, offset: Offset(1, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            report.text.isEmpty ? '(mot déjà effacé)' : '« ${report.text} »',
            style: BookText.hand(size: 21, color: BookColors.ink),
          ),
          const SizedBox(height: 6),
          Text(
            [
              if (report.author.isNotEmpty) 'Écrit par ${report.author}',
              if (report.reporter.isNotEmpty) 'signalé par ${report.reporter}',
              formatFrenchDateTime(report.createdAt),
            ].join(' · '),
            style: BookText.caption(size: 13.5),
          ),
          if (report.reason.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Raison : ${report.reason}', style: BookText.body(size: 14.5, color: BookColors.inkSoft)),
            ),
          if (status != null)
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 4),
              child: Text(status, style: BookText.label(size: 11, color: BookColors.inkSoft)),
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: () => _handle(ref, remove: false), child: const Text('Ignorer')),
                const SizedBox(width: 6),
                FilledButton.icon(
                  onPressed: report.commentId == null ? null : () => _handle(ref, remove: true),
                  style: FilledButton.styleFrom(backgroundColor: BookColors.seal),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Retirer le mot'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _CrashTile extends StatelessWidget {
  const _CrashTile({required this.crash});

  final CrashReport crash;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onLongPress: () async {
          await Clipboard.setData(ClipboardData(text: '${crash.error}\n${crash.stack}'));
          showBookToast('Plantage copié.');
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(crash.error, maxLines: 3, overflow: TextOverflow.ellipsis, style: BookText.body(size: 14.5)),
              Text(
                '${formatFrenchDateTime(crash.createdAt)} · version ${crash.appVersion} · ${crash.device}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BookText.caption(size: 12.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AlertTile extends StatelessWidget {
  const _AlertTile({required this.alert, required this.onUnblock});

  final SecurityAlert alert;
  final VoidCallback onUnblock;

  @override
  Widget build(BuildContext context) {
    final when = alert.createdAt == null ? '' : formatFrenchDateTime(alert.createdAt);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: BookColors.paperLight,
        borderRadius: BorderRadius.circular(14),
        border:
            Border.all(color: alert.isBlocked ? BookColors.seal : BookColors.line, width: alert.isBlocked ? 1.6 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(alert.who, style: BookText.heading(size: 17)),
          const SizedBox(height: 4),
          Text(
            alert.isMediaQuota
                ? '${alert.hits} Mo de photos et de voix en une journée · $when'
                : '${alert.hits} ${alert.actionLabel} d\'un coup · $when',
            style: BookText.caption(size: 14),
          ),
          Text(
            alert.isBlocked ? 'Compte suspendu (lecture seule) pour 24 heures.' : 'Plus suspendu.',
            style: BookText.caption(size: 13.5, color: alert.isBlocked ? BookColors.seal : BookColors.inkFaint),
          ),
          if (alert.isBlocked)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onUnblock,
                icon: const Icon(Icons.lock_open_rounded, size: 18),
                label: const Text('Débloquer'),
              ),
            ),
        ],
      ),
    );
  }
}

class _FeedbackTile extends StatelessWidget {
  const _FeedbackTile({required this.message, required this.onDelete});

  final FeedbackMessage message;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final when = message.createdAt == null ? '' : formatFrenchDateTime(message.createdAt);
    final details = [
      if (message.appVersion.isNotEmpty) 'version ${message.appVersion}',
      if (message.device.isNotEmpty) message.device,
    ].join(' · ');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: BookColors.paperLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: BookColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${message.who} · $when', style: BookText.caption(size: 13.5)),
          if (message.title.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(message.title, style: BookText.heading(size: 17)),
          ],
          const SizedBox(height: 6),
          SelectableText(message.message, style: BookText.body(size: 15)),
          if (details.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(details, style: BookText.caption(size: 13)),
          ],
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: onDelete,
              icon: const Icon(Icons.done_rounded, size: 18),
              label: const Text('Lu, effacer'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Une question proposée : en attente (Accepter / Refuser), dans la file (Retirer) ou publiée.
class _SuggestionTile extends StatelessWidget {
  const _SuggestionTile({required this.suggestion, this.onAccept, this.onRefuse});

  final QuestionSuggestion suggestion;
  final VoidCallback? onAccept;
  final VoidCallback? onRefuse;

  @override
  Widget build(BuildContext context) {
    final s = suggestion;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 6),
      decoration: BoxDecoration(
        color: s.status == 'pending' ? const Color(0xFFFFF4B8) : BookColors.paperLight,
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 3, offset: Offset(1, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.queueRank == null ? s.text : '${s.queueRank}. ${s.text}',
            style: BookText.hand(size: 21, color: BookColors.ink),
          ),
          const SizedBox(height: 4),
          Text('Proposée par ${s.who} · ${formatFrenchDateTime(s.createdAt)}', style: BookText.caption(size: 13)),
          if (onAccept != null || onRefuse != null)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (onRefuse != null)
                  TextButton(
                    onPressed: onRefuse,
                    style: TextButton.styleFrom(foregroundColor: BookColors.seal),
                    child: Text(onAccept == null ? 'Retirer de la file' : 'Refuser'),
                  ),
                if (onAccept != null) ...[
                  const SizedBox(width: 6),
                  FilledButton(onPressed: onAccept, child: const Text('Accepter')),
                ],
              ],
            ),
        ],
      ),
    );
  }
}
