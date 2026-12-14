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
import '../../core/i18n/i18n.dart';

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

  const AdminSection(this.slug, this._title, this.icon);

  final String slug;
  final String _title;
  String get title => tr(_title);
  final IconData icon;

  static AdminSection? fromSlug(String? slug) {
    for (final s in values) {
      if (s.slug == slug) return s;
    }
    return null;
  }
}

Widget get _notAdmin => Scaffold(
    body: BookPage(backLabel: tr('Administration'), children: [EmptyNote(tr('Cette page est réservée à l\'administrateur.'))]));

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
            openReports == 0 ? tr('Rien à traiter') : tr('{0} à traiter', [pluralize(openReports, 'signalement')]),
          AdminSection.questions =>
            tr('{0} en attente · {1} dans la file', [pluralize(pending, 'proposition'), pluralize(queue, 'question')]),
          AdminSection.accounts =>
            '${pluralize(alerts.length, 'alerte')} · ${pluralize(banned.length, 'compte banni', 'comptes bannis')}',
          AdminSection.leaderboard => week.isEmpty
              ? tr('Top 10 de tous les temps et de la semaine')
              : tr('En tête cette semaine : {0} ({1})', [week.first.who, week.first.answers]),
          AdminSection.feedback => feedback.isEmpty ? tr('Aucun message') : pluralize(feedback.length, 'message'),
          AdminSection.technical => stats == null
              ? tr('Stockage, plantages, journal')
              : tr('{0} % du stockage · {1}', [(stats.usedShare * 100).toStringAsFixed(0), pluralize(crashes.length, 'plantage')]),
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
        backLabel: tr('Administration'),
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
      OrnamentDivider(label: tr('À traiter'), padding: EdgeInsets.only(top: 6, bottom: 10)),
      if (reports.isLoading && !reports.hasValue) const PseudoTextLoader(lines: 4),
      if (reports.hasError) EmptyNote(describeErrorText(reports.error)),
      if (reports.hasValue && open.isEmpty) EmptyNote(tr('Aucun signalement en attente.')),
      for (final r in open) _ReportCard(report: r, onDone: refresh),
      if (handled.isNotEmpty) ...[
        OrnamentDivider(label: tr('Déjà traités'), padding: EdgeInsets.only(top: 22, bottom: 10)),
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

    /// Accepter, ou modifier une question déjà dans la file : les deux versions, française et
    /// anglaise. Celle qui manque est traduite automatiquement, à relire avant d'enregistrer.
    Future<void> decide(QuestionSuggestion s, {required bool accept}) async {
      String? text;
      String? textEn;
      if (accept) {
        final api = ref.read(apiProvider);
        var fr = s.lang == 'en' && s.textEn.isEmpty ? '' : s.text;
        var en = s.lang == 'en' && s.textEn.isEmpty ? s.text : s.textEn;
        var note = '';
        if (fr.isEmpty || en.isEmpty) {
          final translated = fr.isEmpty
              ? await api.translateText(en, from: 'en', to: 'fr')
              : await api.translateText(fr, from: 'fr', to: 'en');
          if (!context.mounted) return;
          if (translated == null) {
            note = tr('\n\nTraduction automatique indisponible : écris l\'autre version toi-même.');
          } else if (fr.isEmpty) {
            fr = translated;
          } else {
            en = translated;
          }
        }
        final editing = s.status == 'accepted';
        final values = await showBookTextInput(
          context,
          title: editing ? tr('Modifier cette question') : tr('Accepter cette question'),
          message: (editing
                  ? tr('Elle garde sa place dans la file. Relis bien la version traduite automatiquement.')
                  : tr('Corrige-la si besoin : elle rejoindra la file des questions de la semaine. Relis bien la version traduite automatiquement.')) +
              note,
          fields: [
            BookField(label: tr('Question en français'), initialValue: fr, multiline: true),
            BookField(label: tr('Question en anglais'), initialValue: en, multiline: true, optional: true),
          ],
          confirmLabel: editing ? tr('Enregistrer') : tr('Accepter'),
        );
        if (values == null) return;
        text = values[0].trim();
        textEn = values[1].trim();
      }
      await runBookAction(() async {
        await ref.read(apiProvider).adminDecideSuggestion(s.id, accept: accept, text: text, textEn: textEn);
        ref.invalidate(_suggestionsProvider);
        if (accept && s.status == 'accepted') return tr('Question modifiée.');
        return accept ? tr('Ajoutée à la file.') : (s.status == 'accepted' ? tr('Retirée de la file.') : tr('Question refusée.'));
      });
    }

    return [
      OrnamentDivider(label: tr('Questions proposées'), padding: EdgeInsets.only(top: 6, bottom: 10)),
      if (suggestions.hasError) EmptyNote(describeErrorText(suggestions.error)),
      if (suggestions.hasValue && pending.isEmpty) EmptyNote(tr('Aucune question en attente.')),
      for (final s in pending)
        _SuggestionTile(
          suggestion: s,
          onAccept: () => decide(s, accept: true),
          onRefuse: () => decide(s, accept: false),
        ),
      OrnamentDivider(
        label: tr('File des questions de la semaine ({0})', [queue.length]),
        padding: const EdgeInsets.only(top: 22, bottom: 10),
      ),
      if (suggestions.hasValue && queue.isEmpty)
        EmptyNote(tr('File vide : chaque lundi, une question existante sera tirée au hasard.')),
      for (final s in queue)
        _SuggestionTile(
          suggestion: s,
          onEdit: () => decide(s, accept: true),
          onRefuse: () => decide(s, accept: false),
        ),
      if (published.isNotEmpty) ...[
        OrnamentDivider(label: tr('Déjà publiées'), padding: EdgeInsets.only(top: 22, bottom: 10)),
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
        title: tr('Bannir un compte'),
        message: tr('Son e-mail (celui de son compte Google) ou son code lecteur. Il n\'aura plus accès à rien dans l\'app ni sur le site, jusqu\'à ce que tu le débannisses.'),
        fields: [BookField(label: tr('E-mail ou code lecteur'), hint: tr('Ex. prenom@gmail.com ou K7PM3Q'))],
        confirmLabel: tr('Bannir'),
      );
      final target = values?.first.trim() ?? '';
      if (target.isEmpty || !context.mounted) return;
      final sure = await showBookConfirm(
        context,
        title: tr('Bannir « {0} » ?', [target]),
        message: tr('Le compte ne pourra plus rien lire ni écrire.'),
        confirmLabel: tr('Bannir'),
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
        OrnamentDivider(label: tr('Alertes de sécurité'), padding: EdgeInsets.only(top: 6, bottom: 10)),
        for (final alert in alerts.take(20))
          _AlertTile(
            alert: alert,
            onUnblock: () => runBookAction(() async {
              await ref.read(apiProvider).adminUnblock(alert.userId);
              ref.invalidate(_alertsProvider);
              return tr('Compte débloqué.');
            }),
          ),
      ],
      OrnamentDivider(label: tr('Comptes bannis'), padding: EdgeInsets.only(top: alerts.isEmpty ? 6 : 22, bottom: 10)),
      if (banned.hasError) EmptyNote(describeErrorText(banned.error)),
      if (banned.hasValue && banned.value!.isEmpty) EmptyNote(tr('Aucun compte banni.')),
      for (final b in banned.valueOrNull ?? const <BannedAccount>[])
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.block_rounded, color: BookColors.seal),
          title: Text(b.label, style: BookText.body(size: 15.5)),
          subtitle: Text(tr('Depuis le {0}', [formatFrenchDateTime(b.createdAt)]), style: BookText.caption(size: 13)),
          trailing: TextButton(
            onPressed: () => runBookAction(() async {
              await ref.read(apiProvider).adminUnban(b.id);
              ref.invalidate(_bannedProvider);
              ref.invalidate(_leaderboardProvider);
              return tr('Compte débanni.');
            }),
            child: Text(tr('Débannir')),
          ),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: ban,
          style: OutlinedButton.styleFrom(foregroundColor: BookColors.seal),
          icon: const Icon(Icons.block_rounded, size: 18),
          label: Text(tr('Bannir un compte')),
        ),
      ),
      if (usage.isNotEmpty) ...[
        OrnamentDivider(label: tr('Place par compte'), padding: EdgeInsets.only(top: 22, bottom: 10)),
        for (final u in usage)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(child: Text(u.who, style: BookText.body(size: 15))),
                Text(
                  u.unlimited
                      ? tr('{0} · sans limite', [MediaSpace.mb(u.usedBytes)])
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
      if (feedback.hasValue && feedback.value!.isEmpty) EmptyNote(tr('Aucun message reçu.')),
      for (final f in feedback.valueOrNull ?? const <FeedbackMessage>[])
        _FeedbackTile(
          message: f,
          onDelete: () => runBookAction(() async {
            await ref.read(apiProvider).deleteFeedback(f.id);
            ref.invalidate(_feedbackProvider);
            return tr('Message effacé.');
          }),
        ),
    ];
  }

  List<Widget> _technicalSection(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(_statsProvider).valueOrNull;
    final crashes = ref.watch(_crashesProvider);
    return [
      if (stats != null) _StorageCard(stats: stats),
      OrnamentDivider(label: tr('Plantages'), padding: EdgeInsets.only(top: 22, bottom: 10)),
      if (crashes.hasValue && crashes.value!.isEmpty) EmptyNote(tr('Aucun plantage remonté.')),
      for (final c in crashes.valueOrNull ?? const <CrashReport>[]) _CrashTile(crash: c),
      if ((crashes.valueOrNull ?? const []).isNotEmpty)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () async {
              final ok = await showBookConfirm(
                context,
                title: tr('Vider les plantages ?'),
                message: tr('La liste des plantages remontés sera effacée.'),
                confirmLabel: tr('Vider'),
                destructive: true,
              );
              if (!ok) return;
              await runBookAction(() async {
                await ref.read(apiProvider).clearCrashes();
                ref.invalidate(_crashesProvider);
                ref.invalidate(_statsProvider);
                return tr('Liste vidée.');
              });
            },
            icon: const Icon(Icons.cleaning_services_outlined, size: 18),
            label: Text(tr('Vider la liste')),
          ),
        ),
      OrnamentDivider(label: tr('Journal de ce téléphone'), padding: EdgeInsets.only(top: 22, bottom: 10)),
      if (AppLog.entries.isEmpty) EmptyNote(tr('Aucune erreur depuis l\'ouverture de l\'app.')),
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
          segments: [
            ButtonSegment(value: false, label: Text(tr('De tous les temps'))),
            ButtonSegment(value: true, label: Text(tr('Cette semaine'))),
          ],
          selected: {_week},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _week = s.first),
        ),
        const SizedBox(height: 8),
        Text(
          _week
              ? tr('Réponses écrites depuis lundi 0 h (heure de Paris).')
              : tr('Toutes les réponses écrites. Les comptes démo et bannis ne comptent pas.'),
          style: BookText.caption(size: 13),
        ),
        const SizedBox(height: 14),
        if (board.isLoading && !board.hasValue) const PseudoTextLoader(lines: 5),
        if (board.hasError) EmptyNote(describeErrorText(board.error)),
        if (board.hasValue && entries.isEmpty)
          EmptyNote(_week ? tr('Personne n\'a encore écrit cette semaine.') : tr('Aucune réponse pour l\'instant.')),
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
          Text(pluralize(entry.answers, tr('réponse')), style: BookText.body(size: 15, color: BookColors.inkSoft)),
        ],
      ),
    );
  }
}

String describeErrorText(Object? error) =>
    error == null ? '' : tr('Impossible de charger la liste. Tire la page pour réessayer.');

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
              Expanded(child: Text(tr('Photos et voix sur le serveur'), style: BookText.heading(size: 18))),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: share, minHeight: 10, color: color, backgroundColor: BookColors.line),
          ),
          const SizedBox(height: 8),
          Text(
            tr('{0} sur 1 024 Mo ({1} %) · {2}', [MediaSpace.mb(stats.usedBytes), (stats.usedShare * 100).toStringAsFixed(1), pluralize(stats.files, 'fichier')]),
            style: BookText.body(size: 15),
          ),
          if (alert)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                tr('Attention : plus de 80 % de l\'offre gratuite est utilisée.'),
                style: BookText.body(size: 14.5, color: BookColors.seal).copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          const SizedBox(height: 6),
          if (stats.dbBytes > 0)
            Text(
              tr('Base de données : {0} sur 500 Mo', [MediaSpace.mb(stats.dbBytes)]),
              style: BookText.body(
                  size: 14.5, color: stats.dbBytes >= AdminStats.freeDbBytes * 0.8 ? BookColors.seal : BookColors.ink),
            ),
          Text(
            tr('{0} à traiter · {1} cette semaine', [pluralize(stats.openReports, 'signalement'), pluralize(stats.crashesThisWeek, 'plantage')]),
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
      return remove ? tr('Le mot a été retiré.') : tr('Signalement ignoré.');
    });
    if (ok) await onDone();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = switch (report.status) {
      'removed' => tr('Mot retiré'),
      'ignored' => tr('Ignoré'),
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
            report.text.isEmpty ? tr('(mot déjà effacé)') : '« ${report.text} »',
            style: BookText.hand(size: 21, color: BookColors.ink),
          ),
          const SizedBox(height: 6),
          Text(
            [
              if (report.author.isNotEmpty) tr('Écrit par {0}', [report.author]),
              if (report.reporter.isNotEmpty) tr('signalé par {0}', [report.reporter]),
              formatFrenchDateTime(report.createdAt),
            ].join(' · '),
            style: BookText.caption(size: 13.5),
          ),
          if (report.reason.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(tr('Raison : {0}', [report.reason]), style: BookText.body(size: 14.5, color: BookColors.inkSoft)),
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
                TextButton(onPressed: () => _handle(ref, remove: false), child: Text(tr('Ignorer'))),
                const SizedBox(width: 6),
                FilledButton.icon(
                  onPressed: report.commentId == null ? null : () => _handle(ref, remove: true),
                  style: FilledButton.styleFrom(backgroundColor: BookColors.seal),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: Text(tr('Retirer le mot')),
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
          showBookToast(tr('Plantage copié.'));
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(crash.error, maxLines: 3, overflow: TextOverflow.ellipsis, style: BookText.body(size: 14.5)),
              Text(
                tr('{0} · version {1} · {2}', [formatFrenchDateTime(crash.createdAt), crash.appVersion, crash.device]),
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
                ? tr('{0} Mo de photos et de voix en une journée · {1}', [alert.hits, when])
                : tr('{0} {1} d\'un coup · {2}', [alert.hits, alert.actionLabel, when]),
            style: BookText.caption(size: 14),
          ),
          Text(
            alert.isBlocked ? tr('Compte suspendu (lecture seule) pour 24 heures.') : tr('Plus suspendu.'),
            style: BookText.caption(size: 13.5, color: alert.isBlocked ? BookColors.seal : BookColors.inkFaint),
          ),
          if (alert.isBlocked)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onUnblock,
                icon: const Icon(Icons.lock_open_rounded, size: 18),
                label: Text(tr('Débloquer')),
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
      if (message.appVersion.isNotEmpty) tr('version {0}', [message.appVersion]),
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
              label: Text(tr('Lu, effacer')),
            ),
          ),
        ],
      ),
    );
  }
}

/// Une question proposée : en attente (Accepter / Refuser), dans la file (Retirer) ou publiée.
class _SuggestionTile extends StatelessWidget {
  const _SuggestionTile({required this.suggestion, this.onAccept, this.onEdit, this.onRefuse});

  final QuestionSuggestion suggestion;
  final VoidCallback? onAccept;
  final VoidCallback? onEdit;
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
          if (s.textEn.isNotEmpty && s.textEn != s.text) ...[
            const SizedBox(height: 2),
            Text('EN · ${s.textEn}', style: BookText.body(size: 14, color: BookColors.inkSoft)),
          ] else if (s.lang == 'en') ...[
            const SizedBox(height: 2),
            Text(tr('Proposée en anglais'), style: BookText.caption(size: 13)),
          ],
          const SizedBox(height: 4),
          Text(tr('Proposée par {0} · {1}', [s.who, formatFrenchDateTime(s.createdAt)]), style: BookText.caption(size: 13)),
          if (onAccept != null || onEdit != null || onRefuse != null)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (onRefuse != null)
                  TextButton(
                    onPressed: onRefuse,
                    style: TextButton.styleFrom(foregroundColor: BookColors.seal),
                    child: Text(onAccept == null ? tr('Retirer de la file') : tr('Refuser')),
                  ),
                if (onEdit != null) ...[
                  const SizedBox(width: 6),
                  OutlinedButton(onPressed: onEdit, child: Text(tr('Modifier'))),
                ],
                if (onAccept != null) ...[
                  const SizedBox(width: 6),
                  FilledButton(onPressed: onAccept, child: Text(tr('Accepter'))),
                ],
              ],
            ),
        ],
      ),
    );
  }
}
