part of '../families_screen.dart';

// L'enveloppe d'invitation qui s'ouvre.

/// Une invitation arrive dans une enveloppe fermée. Au toucher, le cachet se brise,
/// le rabat s'ouvre et la lettre glisse vers le haut.
class _Envelope extends ConsumerStatefulWidget {
  const _Envelope({super.key, required this.invitation});

  final Invitation invitation;

  @override
  ConsumerState<_Envelope> createState() => _EnvelopeState();
}

class _EnvelopeState extends ConsumerState<_Envelope> with TickerProviderStateMixin {
  late final AnimationController _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  /// La lettre encore fermée tremble un peu quand on ouvre l'onglet, pour attirer l'œil.
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  Timer? _shakeTimer;

  @override
  void initState() {
    super.initState();
    familiesTabOpened.addListener(_shakeSoon);
    _shakeSoon();
  }

  void _shakeSoon() {
    if (!BookMotion.full) return;
    _shakeTimer?.cancel();
    // On attend que les pages du changement d'onglet aient fini de tourner.
    _shakeTimer = Timer(const Duration(milliseconds: 800), () {
      if (mounted && _open.value == 0) _shake.forward(from: 0);
    });
  }

  @override
  void dispose() {
    familiesTabOpened.removeListener(_shakeSoon);
    _shakeTimer?.cancel();
    _shake.dispose();
    _open.dispose();
    super.dispose();
  }

  void _unseal() {
    if (_open.value > 0) return;
    BookFeedback.play(BookSound.envelope);
    BookFeedback.light();
    if (BookMotion.none) {
      _open.value = 1;
    } else {
      _open.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    final actions = ref.read(bookActionsProvider);
    final invitation = widget.invitation;
    final inviter = invitation.inviter.fullName.isEmpty ? tr('Un proche') : invitation.inviter.fullName;

    final letter = PaperSheet(
      color: const Color(0xFFFFFCF4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('UNE LETTRE POUR TOI'), style: BookText.label(size: 10.5)),
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(
              style: BookText.body(size: 16),
              children: [
                TextSpan(text: inviter, style: const TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: tr(' t\'invite à rejoindre ')),
                TextSpan(text: '« ${invitation.familyName} »', style: const TextStyle(fontStyle: FontStyle.italic)),
                const TextSpan(text: '.'),
              ],
            ),
          ),
          if (invitation.createdAt != null)
            Text(tr('Postée {0}', [relativeFrenchDate(invitation.createdAt)]), style: BookText.caption(size: 13)),
          const SizedBox(height: 6),
          Text(tr('En acceptant, tes pages partagées avec toutes tes familles lui seront aussi visibles.'),
              style: BookText.caption(size: 13)),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            children: [
              TextButton(
                onPressed: () => runBookAction(() => actions.declineInvitation(invitation.id),
                    successFallback: tr('Invitation refusée.')),
                child: Text(tr('Refuser')),
              ),
              FilledButton(
                onPressed: () async {
                  final ok = await runBookAction(
                    () => actions.acceptInvitation(invitation.id),
                    successFallback: tr('Bienvenue dans la famille ! Son livre est sur ton étagère.'),
                  );
                  if (ok) BookFeedback.play(BookSound.chime);
                },
                child: Text(tr('Accepter')),
              ),
            ],
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: AnimatedBuilder(
        animation: Listenable.merge([_open, _shake]),
        builder: (context, _) {
          final v = _open.value;
          final flap = Curves.easeOut.transform((v / 0.45).clamp(0.0, 1.0));
          final slide = Curves.easeOutBack.transform(((v - 0.4) / 0.6).clamp(0.0, 1.0));
          if (v >= 1) return letter;
          final t = _shake.value;
          return Transform.rotate(
            angle: math.sin(t * math.pi * 6) * (1 - t) * 0.045,
            child: GestureDetector(
            onTap: _unseal,
            child: SizedBox(
              height: 150 + slide * 80,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.bottomCenter,
                children: [
                  // La lettre qui sort de l'enveloppe.
                  Positioned(
                    left: 18,
                    right: 18,
                    bottom: 40 + slide * 70,
                    child: Opacity(
                      opacity: v > 0.35 ? 1 : 0,
                      child: Container(
                        height: 110,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFCF4),
                          borderRadius: BorderRadius.circular(3),
                          border: Border.all(color: BookColors.line),
                        ),
                        padding: const EdgeInsets.all(12),
                        child: Text('« ${invitation.familyName} »', style: BookText.hand(size: 24)),
                      ),
                    ),
                  ),
                  // Corps de l'enveloppe.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 140,
                    child: CustomPaint(painter: _EnvelopePainter(flap)),
                  ),
                  if (v < 0.2)
                    Positioned(
                      bottom: 62,
                      child: Transform.scale(
                        scale: 1 + v * 2,
                        child: Opacity(
                          opacity: 1 - v * 5,
                          child: const WaxSeal(
                              size: 44,
                              color: BookColors.seal,
                              child: Icon(Icons.favorite, size: 18, color: Colors.white)),
                        ),
                      ),
                    ),
                  if (v == 0)
                    Positioned(
                      bottom: 12,
                      child: Text(
                        tr('Une lettre de {0} · touche pour l\'ouvrir', [inviter.split('@').first]),
                        style: BookText.hand(size: 18, color: BookColors.inkSoft),
                      ),
                    ),
                ],
              ),
            ),
            ),
          );
        },
      ),
    );
  }
}

class _EnvelopePainter extends CustomPainter {
  _EnvelopePainter(this.flap);

  /// 0 = rabat fermé, 1 = rabat ouvert vers le haut.
  final double flap;

  @override
  void paint(Canvas canvas, Size size) {
    const paper = Color(0xFFF2E3C4);
    final shade = Color.lerp(paper, BookColors.leatherDark, 0.12)!;
    final rect = Offset.zero & size;
    canvas.drawShadow(Path()..addRect(rect), Colors.black, 4, false);
    canvas.drawRect(rect, Paint()..color = paper);
    // Plis du dessous.
    final sides = Path()
      ..moveTo(0, size.height)
      ..lineTo(size.width / 2, size.height * 0.45)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(sides, Paint()..color = shade);
    canvas.drawPath(
      sides,
      Paint()
        ..color = BookColors.paperEdge
        ..style = PaintingStyle.stroke,
    );
    // Rabat : pointe vers le bas, puis retourné vers le haut.
    final tipY = size.height * 0.62 * (1 - 2 * flap);
    final top = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width / 2, tipY)
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(top, Paint()..color = flap > 0.5 ? shade : Color.lerp(paper, Colors.white, 0.2)!);
    canvas.drawPath(
      top,
      Paint()
        ..color = BookColors.paperEdge
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_EnvelopePainter oldDelegate) => oldDelegate.flap != flap;
}
