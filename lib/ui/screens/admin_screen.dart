import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

/// Page de l'administrateur (Snibaw) : petits mots signalés, plantages remontés par l'app,
/// et place occupée par les photos et voix sur l'offre gratuite (1 Go).
class AdminScreen extends ConsumerWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(isAppAdminProvider).valueOrNull ?? false;
    if (!isAdmin) {
      return const Scaffold(body: BookPage(backLabel: 'Signalements', children: [EmptyNote('Cette page est réservée à l\'administrateur.')]));
    }
    final reports = ref.watch(_reportsProvider);
    final crashes = ref.watch(_crashesProvider);
    final stats = ref.watch(_statsProvider).valueOrNull;
    final alerts = ref.watch(_alertsProvider).valueOrNull ?? const <SecurityAlert>[];
    final feedback = ref.watch(_feedbackProvider);
    final usage = ref.watch(_usageProvider).valueOrNull ?? const <AccountUsage>[];

    Future<void> refresh() async {
      ref.invalidate(_reportsProvider);
      ref.invalidate(_crashesProvider);
      ref.invalidate(_statsProvider);
      ref.invalidate(_alertsProvider);
      ref.invalidate(_feedbackProvider);
      ref.invalidate(_usageProvider);
    }

    final open = reports.valueOrNull?.where((r) => r.isOpen).toList() ?? const <AdminReport>[];
    final handled = reports.valueOrNull?.where((r) => !r.isOpen).toList() ?? const <AdminReport>[];

    return Scaffold(
      body: BookPage(
        backLabel: 'Signalements',
        onRefresh: refresh,
        children: [
          if (stats != null) _StorageCard(stats: stats),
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
          if (alerts.isNotEmpty) ...[
            const OrnamentDivider(label: 'Alertes de sécurité', padding: EdgeInsets.only(top: 22, bottom: 10)),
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
          const OrnamentDivider(label: 'Idées et soucis', padding: EdgeInsets.only(top: 22, bottom: 10)),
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
          const OrnamentDivider(label: 'À traiter', padding: EdgeInsets.only(top: 22, bottom: 10)),
          if (reports.isLoading && !reports.hasValue) const PseudoTextLoader(lines: 4),
          if (reports.hasError) EmptyNote(describeErrorText(reports.error)),
          if (reports.hasValue && open.isEmpty) const EmptyNote('Aucun signalement en attente.'),
          for (final r in open) _ReportCard(report: r, onDone: refresh),
          if (handled.isNotEmpty) ...[
            const OrnamentDivider(label: 'Déjà traités', padding: EdgeInsets.only(top: 22, bottom: 10)),
            for (final r in handled.take(20)) _ReportCard(report: r, onDone: refresh),
          ],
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
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}

String describeErrorText(Object? error) => error == null ? '' : 'Impossible de charger la liste. Tire la page pour réessayer.';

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
        border: Border.all(color: alert.isBlocked ? BookColors.seal : BookColors.line, width: alert.isBlocked ? 1.6 : 1),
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
