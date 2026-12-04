import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Family;

import '../../core/router/navigation.dart';
import '../../core/theme/book_theme.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../state/providers.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/book_page.dart';
import '../widgets/ornaments.dart';
import '../widgets/paper.dart';

class FamiliesScreen extends ConsumerWidget {
  const FamiliesScreen({super.key});

  Future<void> _createFamily(BuildContext context, WidgetRef ref) async {
    final values = await showBookTextInput(
      context,
      title: 'Un nouveau volume',
      message: 'Donne un nom à ta famille. Tu pourras ensuite y inviter tes proches.',
      fields: const [BookField(label: 'Nom de la famille', hint: 'Les Dupont')],
      confirmLabel: 'Créer',
    );
    if (values == null) return;
    await runBookAction(() => ref.read(bookActionsProvider).createFamily(values.first), successFallback: 'Famille créée.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invitations = ref.watch(invitationsProvider).valueOrNull ?? const <Invitation>[];

    return AsyncBook<Library>(
      value: ref.watch(libraryProvider),
      builder: (library) => BookPage(
        onRefresh: () => refreshBook(ref),
        children: [
          const SectionLabel('Familles', color: BookColors.rose),
          const SizedBox(height: 6),
          Text('Ta bibliothèque', style: BookText.display(size: 33)),
          const SizedBox(height: 6),
          Text('Chaque famille est un volume, écrit à plusieurs mains.', style: BookText.caption(size: 15)),
          if (invitations.isNotEmpty) ...[
            const OrnamentDivider(label: 'Courrier', padding: EdgeInsets.only(top: 26, bottom: 16)),
            for (final invitation in invitations) _InvitationLetter(invitation: invitation),
          ],
          const OrnamentDivider(label: 'Sur l\'étagère', padding: EdgeInsets.only(top: 26, bottom: 22)),
          if (library.families.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 18),
              child: EmptyNote('Ton étagère est vide. Crée le premier volume de ta famille, ou demande à un proche de t\'inviter.'),
            ),
          _Bookshelf(library: library, onCreate: () => _createFamily(context, ref)),
          const SizedBox(height: 8),
          _ReaderNumberNote(me: library.me),
        ],
      ),
    );
  }
}

class _InvitationLetter extends ConsumerWidget {
  const _InvitationLetter({required this.invitation});

  final Invitation invitation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = ref.read(bookActionsProvider);
    final inviter = invitation.inviterEmail.isEmpty ? 'Un proche' : invitation.inviterEmail;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: PaperSheet(
        color: const Color(0xFFF8EEDA),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const WaxSeal(size: 42, child: Icon(Icons.mail_outline_rounded, size: 20, color: BookColors.paperLight)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('UNE LETTRE POUR TOI', style: BookText.label(size: 10.5)),
                  const SizedBox(height: 6),
                  Text.rich(
                    TextSpan(
                      style: BookText.body(size: 16),
                      children: [
                        TextSpan(text: inviter, style: const TextStyle(fontWeight: FontWeight.w700)),
                        const TextSpan(text: ' t\'invite à rejoindre '),
                        TextSpan(text: '« ${invitation.circleName} »', style: const TextStyle(fontStyle: FontStyle.italic)),
                        const TextSpan(text: '.'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: () => runBookAction(() => actions.declineInvitation(invitation.id), successFallback: 'Invitation refusée.'),
                        child: const Text('Refuser'),
                      ),
                      FilledButton(
                        onPressed: () => runBookAction(() => actions.acceptInvitation(invitation.id), successFallback: 'Bienvenue dans la famille !'),
                        child: const Text('Accepter'),
                      ),
                    ],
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

/// Les familles rangées comme des livres sur une étagère.
class _Bookshelf extends StatelessWidget {
  const _Bookshelf({required this.library, required this.onCreate});

  final Library library;
  final VoidCallback onCreate;

  static const _spineWidth = 58.0;
  static const _gap = 10.0;

  @override
  Widget build(BuildContext context) {
    final books = <Widget>[
      for (final family in library.families) _Spine(family: family, pages: library.pagesInFamily(family.id)),
      _NewSpine(onTap: onCreate),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final perRow = math.max(1, ((constraints.maxWidth - 16) / (_spineWidth + _gap)).floor());
        final rows = <List<Widget>>[
          for (var i = 0; i < books.length; i += perRow) books.sublist(i, math.min(i + perRow, books.length)),
        ];
        return Column(
          children: [
            for (final row in rows) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final book in row) Padding(padding: const EdgeInsets.only(right: _gap), child: book),
                  ],
                ),
              ),
              const _Shelf(),
              const SizedBox(height: 26),
            ],
          ],
        );
      },
    );
  }
}

class _Spine extends StatelessWidget {
  const _Spine({required this.family, required this.pages});

  final Family family;
  final int pages;

  @override
  Widget build(BuildContext context) {
    final color = BookColors.spine(family.id);
    final height = 150.0 + (family.id * 37) % 42;

    return Semantics(
      button: true,
      label: 'Famille ${family.name}',
      child: GestureDetector(
        onTap: () => context.openFamily(family.id),
        child: Container(
          width: _Bookshelf._spineWidth,
          height: height,
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
            gradient: LinearGradient(
              colors: [
                Color.lerp(color, Colors.black, 0.35)!,
                Color.lerp(color, Colors.white, 0.1)!,
                color,
                Color.lerp(color, Colors.black, 0.4)!,
              ],
              stops: const [0, 0.3, 0.7, 1],
            ),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 4, offset: const Offset(2, 0))],
          ),
          child: Column(
            children: [
              const SizedBox(height: 12),
              const _GoldBand(),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: RotatedBox(
                    quarterTurns: 3,
                    child: Center(
                      child: Text(
                        family.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textScaler: TextScaler.noScaling,
                        style: BookText.heading(size: 18, color: BookColors.goldLight),
                      ),
                    ),
                  ),
                ),
              ),
              const _GoldBand(),
              const SizedBox(height: 6),
              Text(
                '$pages p.',
                textScaler: TextScaler.noScaling,
                style: BookText.label(size: 9, color: BookColors.goldLight).copyWith(letterSpacing: 0.5),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

class _GoldBand extends StatelessWidget {
  const _GoldBand();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(height: 1.2, color: BookColors.goldLight.withValues(alpha: 0.8)),
        const SizedBox(height: 3),
        Container(height: 1.2, color: BookColors.goldLight.withValues(alpha: 0.8)),
      ],
    );
  }
}

class _NewSpine extends StatelessWidget {
  const _NewSpine({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Créer une famille',
      child: GestureDetector(
        onTap: onTap,
        child: CustomPaint(
          painter: _DashedBorderPainter(),
          child: SizedBox(
            width: _Bookshelf._spineWidth,
            height: 160,
            child: Column(
              children: [
                const SizedBox(height: 14),
                const Icon(Icons.add_rounded, color: BookColors.inkSoft),
                Expanded(
                  child: RotatedBox(
                    quarterTurns: 3,
                    child: Center(
                      child: Text(
                        'Nouvelle famille',
                        maxLines: 1,
                        textScaler: TextScaler.noScaling,
                        style: BookText.caption(size: 15),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = BookColors.inkFaint
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(3)));
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 9) {
        canvas.drawPath(metric.extractPath(d, d + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) => false;
}

class _Shelf extends StatelessWidget {
  const _Shelf();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 13,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(2),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF9A6B45), Color(0xFF6E4429), Color(0xFF4F2F1C)],
        ),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.28), blurRadius: 8, offset: const Offset(0, 5))],
      ),
    );
  }
}

class _ReaderNumberNote extends StatelessWidget {
  const _ReaderNumberNote({required this.me});

  final Person me;

  @override
  Widget build(BuildContext context) {
    return PaperSheet(
      padding: const EdgeInsets.fromLTRB(18, 12, 8, 12),
      child: Row(
        children: [
          const Icon(Icons.badge_outlined, color: BookColors.gold),
          const SizedBox(width: 12),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: BookText.body(size: 15, color: BookColors.inkSoft),
                children: [
                  const TextSpan(text: 'Ton numéro de lecteur est le '),
                  TextSpan(
                    text: 'n°${me.id}',
                    style: const TextStyle(fontWeight: FontWeight.w700, color: BookColors.ink),
                  ),
                  const TextSpan(text: '. Donne-le à un proche pour qu\'il t\'invite dans sa famille.'),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'Copier le numéro',
            icon: const Icon(Icons.copy_rounded, size: 20, color: BookColors.inkSoft),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: '${me.id}'));
              showBookToast('Numéro copié.');
            },
          ),
        ],
      ),
    );
  }
}
