part of '../home_screen.dart';

// Le petit mot du jour qu'on décolle, et sa pliure.

/// La question du jour, sur un post-it jaune pâle scotché en haut, écrit à la main.
/// Il se soulève quand on le touche ; une fois la page écrite, il se replie en bandeau, avec un
/// compte à rebours jusqu'au prochain souvenir et ce que la famille a répondu.
/// On peut en tirer un autre (quelques fois par jour) ou le passer (« pas aujourd'hui »).
class _DailyNote extends ConsumerStatefulWidget {
  const _DailyNote();

  @override
  ConsumerState<_DailyNote> createState() => _DailyNoteState();
}

class _DailyNoteState extends ConsumerState<_DailyNote> with TickerProviderStateMixin {
  static const _noteColor = Color(0xFFFCEFC7);
  static const _handInk = Color(0xFF5B4636);

  bool _expanded = false;
  Timer? _ticker;

  /// Soulèvement du coin quand on touche le post-it.
  late final AnimationController _peel = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  /// Post-it qu'on arrache quand on tire une autre question.
  late final AnimationController _tear = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _peel.dispose();
    _tear.dispose();
    super.dispose();
  }

  void _wiggle() {
    if (!BookMotion.full) return;
    _peel.forward(from: 0).then((_) => _peel.reverse());
  }

  Future<void> _replace(Question? Function() action, {required String failure}) async {
    BookFeedback.play(BookSound.page);
    if (BookMotion.full) await _tear.forward(from: 0);
    final next = action();
    if (next == null) showBookToast(failure);
    if (mounted) {
      setState(() => _expanded = false);
      _tear.value = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryProvider).valueOrNull;
    final pick = ref.watch(dailyPickProvider).valueOrNull;
    if (library == null) return const SizedBox.shrink();

    if (pick == null) {
      return PaperSheet(
        child: Column(
          children: [
            const WaxSeal(size: 44, child: Icon(Icons.auto_awesome, color: BookColors.paperLight)),
            const SizedBox(height: 10),
            Text('Ton livre est complet', style: BookText.heading()),
            const SizedBox(height: 4),
            Text(
              'Tu as répondu à toutes les questions. Il ne reste qu\'à relire les pages de ta famille.',
              textAlign: TextAlign.center,
              style: BookText.caption(size: 15),
            ),
          ],
        ),
      );
    }

    final question = pick.question;
    final written = pick.written;
    final family = library.othersAnswersFor(question.id);
    final category = library.categoryOf(question);
    final collapsed = written && !_expanded;
    final actions = ref.read(dailyActionsProvider);

    final now = DateTime.now();
    final midnight = DateTime(now.year, now.month, now.day + 1);
    final left = midnight.difference(now);
    final countdown = left.inHours >= 1 ? '${left.inHours} h' : '${left.inMinutes.clamp(1, 59)} min';

    final header = Row(
      children: [
        Expanded(
          child: Text(
            written ? 'Souvenir du jour  ·  écrit' : 'Souvenir du jour',
            style: BookText.hand(size: 20, color: _handInk.withValues(alpha: 0.75)),
          ),
        ),
        if (written) ...[
          Text('prochain dans $countdown', style: BookText.hand(size: 17, color: _handInk.withValues(alpha: 0.5))),
          Icon(collapsed ? Icons.expand_more_rounded : Icons.expand_less_rounded, color: _handInk.withValues(alpha: 0.6)),
        ] else if (category != null)
          Flexible(
            child: Text(
              category.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BookText.hand(size: 18, color: _handInk.withValues(alpha: 0.55)),
            ),
          ),
      ],
    );

    final smallButton = TextButton.styleFrom(
      foregroundColor: _handInk,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      minimumSize: const Size(0, 32),
      textStyle: BookText.hand(size: 18),
    );

    final body = collapsed
        ? header
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              header,
              const SizedBox(height: 2),
              Text(question.fullTitle, style: BookText.hand(size: 26, color: _handInk)),
              const SizedBox(height: 10),
              Row(
                children: [
                  FilledButton.icon(
                    onPressed: () => written ? context.openQuestion(question.id) : context.openWriter(question.id),
                    style: FilledButton.styleFrom(
                      backgroundColor: BookColors.leather,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      minimumSize: const Size(0, 36),
                      shape: const StadiumBorder(),
                      textStyle: BookText.body(size: 15).copyWith(fontWeight: FontWeight.w600),
                    ),
                    icon: Icon(written ? Icons.menu_book_rounded : Icons.edit_rounded, size: 16),
                    label: Text(written ? 'Relire' : 'Écrire ce souvenir'),
                  ),
                  const Spacer(),
                  if (family.isNotEmpty && !written)
                    TextButton(
                      onPressed: () => context.openQuestion(question.id),
                      style: smallButton,
                      child: Text('La famille (${family.length})'),
                    ),
                ],
              ),
              if (!written)
                Wrap(
                  spacing: 4,
                  children: [
                    TextButton.icon(
                      onPressed: pick.drawsLeft > 0
                          ? () => _replace(actions.drawAnother, failure: 'Plus d\'autre question pour aujourd\'hui.')
                          : null,
                      style: smallButton,
                      icon: const Icon(Icons.casino_outlined, size: 16),
                      label: Text(pick.drawsLeft > 0 ? 'Une autre (${pick.drawsLeft})' : 'Plus de tirage aujourd\'hui'),
                    ),
                    TextButton.icon(
                      onPressed: () => _replace(actions.skipToday, failure: 'Aucune autre question à proposer.'),
                      style: smallButton,
                      icon: const Icon(Icons.bedtime_outlined, size: 16),
                      label: const Text('Pas aujourd\'hui'),
                    ),
                  ],
                ),
            ],
          );

    final note = AnimatedBuilder(
      animation: Listenable.merge([_peel, _tear]),
      builder: (context, child) {
        final peel = Curves.easeOut.transform(_peel.value);
        final tear = Curves.easeInCubic.transform(_tear.value);
        return Transform(
          alignment: Alignment.topCenter,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0015)
            ..translateByDouble(tear * 60, tear * -40, 0, 1)
            ..rotateZ(-0.012 + tear * 0.35)
            ..rotateX(-peel * 0.18),
          child: Opacity(opacity: 1 - tear, child: child),
        );
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              _wiggle();
              if (written) setState(() => _expanded = !_expanded);
            },
            child: AnimatedSize(
              duration: BookMotion.scaled(const Duration(milliseconds: 260)),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: CustomPaint(
                foregroundPainter: _PeelCornerPainter(_peel),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color.lerp(_noteColor, Colors.white, 0.35)!, _noteColor],
                    ),
                    borderRadius: BorderRadius.circular(3),
                    boxShadow: [
                      BoxShadow(color: BookColors.leatherDark.withValues(alpha: 0.13), blurRadius: 8, offset: const Offset(1, 4)),
                    ],
                  ),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(18, collapsed ? 14 : 18, 14, collapsed ? 10 : 8),
                    child: body,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: -10,
            left: 0,
            right: 0,
            child: Center(child: TapeStrip(width: collapsed ? 64 : 84)),
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          note,
          // Une fois la page écrite, ce que la famille a répondu, juste sous le post-it replié.
          if (written && family.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final a in family.take(3))
              _FamilyLine(answer: a, library: library, onTap: () => context.openQuestion(question.id)),
          ],
        ],
      ),
    );
  }
}

class _PeelCornerPainter extends CustomPainter {
  _PeelCornerPainter(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final v = Curves.easeOut.transform(animation.value);
    if (v <= 0.01) return;
    final d = 26 * v;
    final corner = Offset(size.width, size.height);
    final fold = Path()
      ..moveTo(corner.dx - d, corner.dy)
      ..lineTo(corner.dx - d * 0.9, corner.dy - d * 0.9)
      ..lineTo(corner.dx, corner.dy - d)
      ..close();
    canvas.drawPath(
      Path()
        ..moveTo(corner.dx - d, corner.dy)
        ..lineTo(corner.dx, corner.dy)
        ..lineTo(corner.dx, corner.dy - d)
        ..close(),
      Paint()..color = BookColors.paper,
    );
    canvas.drawShadow(fold, Colors.black, 2, false);
    canvas.drawPath(fold, Paint()..color = const Color(0xFFF3DFA4));
  }

  @override
  bool shouldRepaint(_PeelCornerPainter oldDelegate) => false;
}
