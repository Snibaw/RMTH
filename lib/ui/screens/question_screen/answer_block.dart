part of '../question_screen.dart';

// Une page de réponse et sa lettrine.

/// Une réponse. Toucher sa propre page ouvre la réécriture (où l'on peut aussi l'arracher) ;
/// toucher la page d'un proche y colle un post-it ; toucher son nom ouvre son profil.
class _AnswerBlock extends ConsumerStatefulWidget {
  const _AnswerBlock({
    required this.answer,
    required this.library,
    required this.color,
    required this.mine,
  });

  final Answer answer;
  final Library library;
  final Color color;
  final bool mine;

  @override
  ConsumerState<_AnswerBlock> createState() => _AnswerBlockState();
}

class _AnswerBlockState extends ConsumerState<_AnswerBlock> {
  @override
  Widget build(BuildContext context) {
    final store = ref.watch(localStoreProvider);
    final answer = widget.answer;
    final library = widget.library;
    final author = library.person(answer.userId);
    final mine = widget.mine;
    final ink = BookColors.deepen(widget.color, 0.3);

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (mine)
          Row(
            children: [
              Expanded(child: SectionLabel(tr('Ta page'), color: ink)),
              Icon(Icons.edit_outlined, size: 18, color: ink),
              const SizedBox(width: 4),
              Text(tr('Toucher pour réécrire'), style: BookText.caption(size: 12.5, color: ink)),
            ],
          )
        else
          InkWell(
            borderRadius: BorderRadius.circular(30),
            onTap: () => context.openReader(author.id),
            child: Row(
              children: [
                PersonAvatar(person: author, size: 34),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(author.displayName, style: BookText.body(size: 15.5).copyWith(fontWeight: FontWeight.w600)),
                      Text(formatWrittenOn(answer.lastUpdated), style: BookText.caption(size: 13)),
                    ],
                  ),
                ),
                if (isNewAnswer(answer, store)) const NewRibbon(),
              ],
            ),
          ),
        SizedBox(height: mine ? 10 : 10),
        if (answer.isVoiceOnly)
          _ToldAloudLabel(color: widget.color)
        else
          IlluminatedDropCap(text: answer.text, style: BookText.prose(size: mine ? 18 : 16), color: widget.color),
        AnswerMeta(answer: answer, library: library),
        AnswerMedia(answerId: answer.id),
        if (mine)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                tr('— {0}, le {1}', [library.me.displayName, formatWrittenOn(answer.lastUpdated)]),
                style: BookText.caption(size: 14.5),
              ),
            ),
          ),
      ],
    );

    // Sa propre page ressort : papier clair, liseré de la couleur du chapitre, légère ombre.
    // Celles des proches restent à plat, sur la page.
    final sheet = mine
        ? Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(
              color: BookColors.paperLight,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: widget.color.withValues(alpha: 0.75), width: 1.8),
              boxShadow: [
                BoxShadow(
                    color: BookColors.leatherDark.withValues(alpha: 0.12), blurRadius: 12, offset: const Offset(0, 4))
              ],
            ),
            child: content,
          )
        : Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: content);

    return Padding(
      padding: EdgeInsets.only(bottom: mine ? 0 : 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: mine
                  ? () => context.openWriter(answer.questionId)
                  : () => writePostIt(context, ref, answer: answer, library: library),
              child: sheet,
            ),
          ),
          const SizedBox(height: 8),
          PageSocial(answer: answer, library: library),
        ],
      ),
    );
  }
}

/// Mention des pages racontées plutôt qu'écrites.
class _ToldAloudLabel extends StatelessWidget {
  const _ToldAloudLabel({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    final ink = BookColors.deepen(color, 0.45);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(Icons.record_voice_over_outlined, size: 22, color: ink),
          const SizedBox(width: 8),
          Text(Answer.toldAloudLabel, style: BookText.hand(size: 24, color: ink)),
        ],
      ),
    );
  }
}

/// Page enregistrée sans réseau : elle attend sur le téléphone avant de partir dans le livre.
class _WaitingPage extends ConsumerWidget {
  const _WaitingPage({required this.page, required this.color});

  final PageToSend page;
  final Color color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: BookColors.paperLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: BookColors.gold.withValues(alpha: 0.7), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.schedule_send_outlined, size: 20, color: BookColors.leather),
              const SizedBox(width: 8),
              Expanded(child: Text(tr('En attente d\'envoi'), style: BookText.label(size: 12, color: BookColors.leather))),
              TextButton(
                onPressed: () async {
                  final sent = await ref.read(outboxProvider).flush();
                  showBookToast(sent > 0
                      ? tr('Ta page est partie dans le livre.')
                      : tr('Toujours pas de réseau : on réessaiera tout seuls.'));
                },
                child: Text(tr('Réessayer')),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            page.toldAloud ? Answer.toldAloudLabel : page.text,
            maxLines: 6,
            overflow: TextOverflow.ellipsis,
            style: BookText.prose(size: 16, color: BookColors.inkSoft),
          ),
          const SizedBox(height: 6),
          Text(
            tr('Ta page est gardée sur ce téléphone et partira toute seule dès que la connexion reviendra.'),
            style: BookText.caption(size: 13.5),
          ),
        ],
      ),
    );
  }
}

/// Lettrine enluminée : un petit cadre décoré dans la couleur du chapitre.
class IlluminatedDropCap extends StatelessWidget {
  const IlluminatedDropCap({super.key, required this.text, required this.style, required this.color});

  final String text;
  final TextStyle style;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: text.trim().length < 60
          ? null
          : _IlluminationPainter(
              color, MediaQuery.textScalerOf(context).scale(style.fontSize ?? 16) * (style.height ?? 1.5)),
      child: DropCapText(text, style: style, capColor: BookColors.deepen(color, 0.25)),
    );
  }
}

class _IlluminationPainter extends CustomPainter {
  _IlluminationPainter(this.color, this.lineHeight);

  final Color color;
  final double lineHeight;

  @override
  void paint(Canvas canvas, Size size) {
    final s = lineHeight * 2;
    final rect = Rect.fromLTWH(-4, 0, s * 0.82, s);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(4)),
      Paint()..color = color.withValues(alpha: 0.16),
    );
    final dot = Paint()..color = color.withValues(alpha: 0.5);
    for (final o in [rect.topLeft, rect.topRight, rect.bottomLeft, rect.bottomRight]) {
      canvas.drawCircle(o + Offset(o.dx == rect.left ? 4 : -4, o.dy == rect.top ? 4 : -4), 1.8, dot);
    }
    final vine = Paint()
      ..color = color.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()
      ..moveTo(rect.left + 3, rect.bottom - 3)
      ..quadraticBezierTo(rect.left - 6, rect.center.dy, rect.left + 3, rect.top + 3);
    canvas.drawPath(path, vine);
  }

  @override
  bool shouldRepaint(_IlluminationPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.lineHeight != lineHeight;
}

/// Page vierge réglée qui invite à écrire.
class _BlankPage extends ConsumerWidget {
  const _BlankPage({required this.questionId, required this.color, required this.library});

  final int questionId;
  final Color color;
  final Library library;

  Future<void> _setSkipped(WidgetRef ref, bool skipped) => setQuestionSkipped(ref, questionId, skipped);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // « Je ne suis pas concerné » est dans le menu ⋮ en haut de la page (_SkipMenu), loin du bouton
    // « Écrire ma page » : on ne le touche plus sans le vouloir.
    final skipped = library.isSkippedByMe(questionId);
    return PaperSheet(
      padding: EdgeInsets.zero,
      onTap: skipped ? null : () => context.openWriter(questionId),
      child: CustomPaint(
        painter: RuledLinesPainter(lineHeight: 30, topOffset: 8, marginColor: color, marginX: 22),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(36, 22, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      skipped ? tr('Tu n\'es pas concerné par cette question.') : tr('Cette page t\'attend…'),
                      style: BookText.prose(size: 19, color: BookColors.inkSoft),
                    ),
                  ),
                  Transform.rotate(
                    angle: skipped ? 0 : 0.6,
                    child: Icon(skipped ? Icons.do_not_disturb_on_outlined : Icons.edit,
                        color: BookColors.goldLight, size: 34),
                  ),
                ],
              ),
              const SizedBox(height: 30),
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (skipped)
                    TextButton(
                      onPressed: () => _setSkipped(ref, false),
                      child: Text(tr('Finalement, je suis concerné')),
                    ),
                  FilledButton.icon(
                    onPressed: () => context.openWriter(questionId),
                    icon: const Icon(Icons.edit_outlined, size: 19),
                    label: Text(tr('Écrire ma page')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Marque (ou démarque) une question « je ne suis pas concerné ».
Future<void> setQuestionSkipped(WidgetRef ref, int questionId, bool skipped) => runBookAction(
      () async {
        await ref.read(bookActionsProvider).setSkipped(questionId, skipped);
        return null;
      },
      successFallback: skipped
          ? tr('Question mise de côté : elle compte comme faite pour toi.')
          : tr('La question est de nouveau à écrire.'),
    );

/// Menu ⋮ discret en haut de la page, à côté du chapitre : « Je ne suis pas concerné ».
/// Il faut deux gestes (ouvrir le menu, puis choisir), et il est loin de la zone d'écriture.
class _SkipMenu extends ConsumerWidget {
  const _SkipMenu({required this.questionId});

  final int questionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      width: 32,
      height: 24,
      child: PopupMenuButton<String>(
        tooltip: tr('Plus d\'options'),
        padding: EdgeInsets.zero,
        iconSize: 20,
        icon: const Icon(Icons.more_vert_rounded, color: BookColors.inkFaint),
        onSelected: (_) => setQuestionSkipped(ref, questionId, true),
        itemBuilder: (context) => [
          PopupMenuItem(
            value: 'skip',
            child: Row(
              children: [
                Icon(Icons.do_not_disturb_on_outlined, size: 20, color: BookColors.inkSoft),
                SizedBox(width: 10),
                Text(tr('Je ne suis pas concerné')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
