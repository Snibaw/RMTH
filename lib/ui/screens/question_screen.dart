import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/router/navigation.dart';
import '../../core/services/book_feedback.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../state/local_store.dart';
import '../../state/providers.dart';
import '../widgets/avatars.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/book_page.dart';
import '../widgets/memory_card.dart';
import '../widgets/ornaments.dart';
import '../widgets/paper.dart';

class QuestionScreen extends ConsumerWidget {
  const QuestionScreen({super.key, required this.questionId});

  final int questionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncBook<Library>(
      value: ref.watch(libraryProvider),
      backLabel: 'Retour',
      builder: (library) {
        final question = library.question(questionId);
        if (question == null) {
          return const BookPage(backLabel: 'Retour', children: [EmptyNote('Cette page est introuvable.')]);
        }
        return _QuestionContent(question: question, library: library);
      },
    );
  }
}

/// Une page du livre : sa réponse, celles de la famille, et de quoi passer à la page voisine.
class _QuestionContent extends ConsumerStatefulWidget {
  const _QuestionContent({required this.question, required this.library});

  final Question question;
  final Library library;

  @override
  ConsumerState<_QuestionContent> createState() => _QuestionContentState();
}

class _QuestionContentState extends ConsumerState<_QuestionContent> {
  final _tts = FlutterTts();
  int? _speaking;
  int? _familyFilter;
  int? _compareWith;

  @override
  void initState() {
    super.initState();
    _tts.setLanguage('fr-FR');
    _tts.setSpeechRate(0.45);
    _tts.setCompletionHandler(() {
      if (mounted) setState(() => _speaking = null);
    });
    // Les pages de la famille ouvertes ici ne sont plus « nouvelles ».
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(localStoreProvider).markSeen([
        for (final a in widget.library.othersAnswersFor(widget.question.id)) (a.id, a.lastUpdated),
      ]);
    });
  }

  @override
  void dispose() {
    _tts.stop();
    super.dispose();
  }

  Future<void> _speak(Answer answer) async {
    if (_speaking == answer.id) {
      await _tts.stop();
      setState(() => _speaking = null);
      return;
    }
    await _tts.stop();
    setState(() => _speaking = answer.id);
    final result = await _tts.speak(answer.text);
    if (result != 1 && mounted) {
      setState(() => _speaking = null);
      showBookToast('La lecture à voix haute n\'est pas disponible.', error: true);
    }
  }

  void _goTo(Question? target, {required bool back}) {
    if (target == null) return;
    BookFeedback.play(BookSound.page);
    final segments = GoRouterState.of(context).uri.pathSegments;
    final root = segments.isEmpty ? '/accueil' : '/${segments.first}';
    context.pushReplacement('$root/question/${target.id}', extra: {'back': back});
  }

  @override
  Widget build(BuildContext context) {
    final library = widget.library;
    final question = widget.question;
    final category = library.categoryOf(question);
    final chapter = library.chapterNumber(question.categoryId);
    final page = library.pageNumber(question.id);
    final color = category?.color ?? BookColors.chapter(chapter - 1);
    final mine = library.myAnswerFor(question.id);
    final filterIds = _familyFilter == null ? null : library.memberIdsOf(_familyFilter!);
    final others = library.othersAnswersFor(question.id).where((a) => filterIds == null || filterIds.contains(a.userId)).toList();
    final authors = library.authorsOf(question.id);
    final index = library.questions.indexWhere((q) => q.id == question.id);
    final previous = index > 0 ? library.questions[index - 1] : null;
    final next = index >= 0 && index < library.questions.length - 1 ? library.questions[index + 1] : null;
    final compared = _compareWith == null ? null : others.where((a) => a.userId == _compareWith).firstOrNull;

    final content = BookPage(
      backLabel: category?.title ?? 'Retour',
      tint: category?.pageColor,
      onRefresh: () => refreshBook(ref),
      children: [
        ChapterLabel(chapter, suffix: 'PAGE $page', color: color),
        const SizedBox(height: 10),
        Text(question.fullTitle, style: BookText.display(size: 30)),
        if (authors.isNotEmpty) ...[
          const SizedBox(height: 16),
          Row(
            children: [
              AvatarStack(people: authors, size: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  authors.length == 1 ? '1 plume a écrit cette page' : '${authors.length} plumes ont écrit cette page',
                  style: BookText.caption(),
                ),
              ),
            ],
          ),
        ],
        const OrnamentDivider(padding: EdgeInsets.symmetric(vertical: 22)),
        if (compared != null && mine != null)
          _SideBySide(mine: mine, other: compared, library: library, color: color, onClose: () => setState(() => _compareWith = null))
        else if (mine != null)
          _AnswerBlock(
            answer: mine,
            library: library,
            color: color,
            mine: true,
            speaking: _speaking == mine.id,
            onSpeak: () => _speak(mine),
          )
        else
          _BlankPage(questionId: question.id, color: color),
        if (library.othersAnswersFor(question.id).isNotEmpty) ...[
          const OrnamentDivider(label: 'La famille raconte', padding: EdgeInsets.only(top: 34, bottom: 14)),
          if (library.families.length > 1)
            Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _FilterChip(label: 'Toutes les familles', selected: _familyFilter == null, onTap: () => setState(() => _familyFilter = null)),
                  for (final f in library.families)
                    _FilterChip(label: f.name, selected: _familyFilter == f.id, onTap: () => setState(() => _familyFilter = f.id)),
                ],
              ),
            ),
          if (others.isEmpty) const EmptyNote('Personne de cette famille n\'a encore écrit cette page.'),
          for (final answer in others)
            _AnswerBlock(
              answer: answer,
              library: library,
              color: color,
              mine: false,
              speaking: _speaking == answer.id,
              onSpeak: () => _speak(answer),
              onCompare: mine == null ? null : () => setState(() => _compareWith = answer.userId),
            ),
        ] else
          const Padding(
            padding: EdgeInsets.only(top: 18),
            child: EmptyNote('Personne d\'autre n\'a encore écrit cette page.'),
          ),
        const SizedBox(height: 10),
        _PageTurner(
          previous: previous,
          next: next,
          onPrevious: () => _goTo(previous, back: true),
          onNext: () => _goTo(next, back: false),
        ),
        PageFooter(page),
      ],
    );

    // Glisser depuis le bord droit tourne la page suivante.
    return Stack(
      fit: StackFit.expand,
      children: [
        content,
        if (next != null)
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: 22,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragEnd: (details) {
                if ((details.primaryVelocity ?? 0) < -250) _goTo(next, back: false);
              },
            ),
          ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      labelStyle: BookText.label(size: 12, color: selected ? Colors.white : BookColors.inkSoft).copyWith(letterSpacing: 0.3),
      selectedColor: BookColors.rose,
      backgroundColor: BookColors.paperLight,
      side: BorderSide(color: selected ? BookColors.rose : BookColors.line),
      shape: const StadiumBorder(),
    );
  }
}

/// Flèches « page précédente / suivante » en bas de page.
class _PageTurner extends StatelessWidget {
  const _PageTurner({required this.previous, required this.next, required this.onPrevious, required this.onNext});

  final Question? previous;
  final Question? next;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    Widget side(Question? q, bool forward, VoidCallback onTap) {
      if (q == null) return const Expanded(child: SizedBox.shrink());
      return Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            child: Column(
              crossAxisAlignment: forward ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!forward) const Icon(Icons.chevron_left_rounded, size: 20, color: BookColors.gold),
                    Text(forward ? 'PAGE SUIVANTE' : 'PAGE PRÉCÉDENTE', style: BookText.label(size: 10.5)),
                    if (forward) const Icon(Icons.chevron_right_rounded, size: 20, color: BookColors.gold),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  q.shortTitle.isNotEmpty ? q.shortTitle : q.fullTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: forward ? TextAlign.right : TextAlign.left,
                  style: BookText.caption(size: 14),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(children: [side(previous, false, onPrevious), const SizedBox(width: 12), side(next, true, onNext)]);
  }
}

/// Une réponse : lettrine, signature, et les petites actions (écouter, signet, note, partager…).
class _AnswerBlock extends ConsumerStatefulWidget {
  const _AnswerBlock({
    required this.answer,
    required this.library,
    required this.color,
    required this.mine,
    required this.speaking,
    required this.onSpeak,
    this.onCompare,
  });

  final Answer answer;
  final Library library;
  final Color color;
  final bool mine;
  final bool speaking;
  final VoidCallback onSpeak;
  final VoidCallback? onCompare;

  @override
  ConsumerState<_AnswerBlock> createState() => _AnswerBlockState();
}

class _AnswerBlockState extends ConsumerState<_AnswerBlock> with SingleTickerProviderStateMixin {
  final _shotKey = GlobalKey();
  bool _showFullDate = false;

  /// La page qu'on arrache se déchire et tombe hors de l'écran.
  late final AnimationController _tear = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));

  @override
  void dispose() {
    _tear.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final confirmed = await showBookConfirm(
      context,
      title: 'Arracher cette page ?',
      message: 'Ton souvenir sera définitivement effacé du livre.',
      confirmLabel: 'Arracher',
      destructive: true,
    );
    if (!confirmed) return;
    if (BookMotion.full) {
      BookFeedback.play(BookSound.envelope);
      await _tear.forward();
    }
    final ok = await runBookAction(
      () => ref.read(bookActionsProvider).deleteAnswer(widget.answer.id),
      successFallback: 'Page arrachée.',
    );
    if (!ok && mounted) _tear.value = 0;
  }

  Future<void> _note(LocalStore store) async {
    final values = await showBookTextInput(
      context,
      title: 'Note de marge',
      message: 'Une note privée, gardée sur ce téléphone (« à lui demander à Noël »…).',
      fields: [BookField(label: 'Ta note', initialValue: store.marginNote(widget.answer.id) ?? '', optional: true)],
      confirmLabel: 'Garder',
    );
    if (values == null) return;
    store.setMarginNote(widget.answer.id, values.first);
  }

  Future<void> _share() async {
    final author = widget.library.person(widget.answer.userId);
    final question = widget.library.question(widget.answer.questionId);
    final text = '« ${question?.fullTitle ?? ''} »\n\n${widget.answer.text}\n\n— ${author.displayName}';
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: BookColors.paperLight,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.copy_rounded),
              title: Text('Copier le texte', style: BookText.body()),
              onTap: () => Navigator.pop(context, 'copy'),
            ),
            ListTile(
              leading: const Icon(Icons.notes_rounded),
              title: Text('Partager le texte', style: BookText.body()),
              onTap: () => Navigator.pop(context, 'text'),
            ),
            ListTile(
              leading: const Icon(Icons.image_outlined),
              title: Text('Partager en image « page de livre »', style: BookText.body()),
              onTap: () => Navigator.pop(context, 'image'),
            ),
          ],
        ),
      ),
    );
    switch (choice) {
      case 'copy':
        await Clipboard.setData(ClipboardData(text: text));
        showBookToast('Page copiée.');
      case 'text':
        await SharePlus.instance.share(ShareParams(text: text));
      case 'image':
        final boundary = _shotKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
        if (boundary == null) return;
        final image = await boundary.toImage(pixelRatio: 2.5);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        if (data == null) return;
        await SharePlus.instance.share(ShareParams(
          files: [XFile.fromData(data.buffer.asUint8List(), mimeType: 'image/png', name: 'page.png')],
          text: question?.fullTitle,
        ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(localStoreProvider);
    final answer = widget.answer;
    final library = widget.library;
    final author = library.person(answer.userId);
    final bookmarked = store.isBookmarked(answer.id);
    final note = store.marginNote(answer.id);
    final question = library.question(answer.questionId);

    final sheet = RepaintBoundary(
      key: _shotKey,
      child: Container(
        color: widget.mine ? null : Colors.transparent,
        padding: const EdgeInsets.only(top: 4, bottom: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.mine)
              SectionLabel('Ta page', color: BookColors.deepen(widget.color, 0.3))
            else
              InkWell(
                borderRadius: BorderRadius.circular(30),
                onTap: () => context.openReader(author.id),
                child: Row(
                  children: [
                    PersonAvatar(person: author, size: 38),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(author.displayName, style: BookText.body(size: 16).copyWith(fontWeight: FontWeight.w600)),
                          GestureDetector(
                            onTap: () => setState(() => _showFullDate = !_showFullDate),
                            child: Text(
                              _showFullDate ? formatFrenchDate(answer.lastUpdated) : relativeFrenchDate(answer.lastUpdated),
                              style: BookText.caption(size: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isNewAnswer(answer, store)) const NewRibbon(),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            IlluminatedDropCap(text: answer.text, style: BookText.prose(size: widget.mine ? 17.5 : 16.5), color: widget.color),
            const SizedBox(height: 10),
            Row(
              children: [
                Text(readingTime(answer.text), style: BookText.caption(size: 13, color: BookColors.inkFaint)),
                const Spacer(),
                if (widget.mine)
                  GestureDetector(
                    onTap: () => setState(() => _showFullDate = !_showFullDate),
                    child: Text(
                      '— ${library.me.displayName}, ${_showFullDate ? formatFrenchDate(answer.lastUpdated) : relativeFrenchDate(answer.lastUpdated)}',
                      style: BookText.caption(size: 14.5),
                    ),
                  ),
              ],
            ),
            if (question != null && !widget.mine) const SizedBox(height: 2),
          ],
        ),
      ),
    );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            sheet,
            // Coin corné en haut à droite : on le touche pour mettre la page en signet.
            Positioned(
              top: -6,
              right: -8,
              child: _DogEar(
                folded: bookmarked,
                color: widget.color,
                onTap: () {
                  BookFeedback.tap();
                  store.toggleBookmark(answer.id);
                  showBookToast(bookmarked ? 'Signet retiré.' : 'Page cornée : elle est dans tes signets (Archives).');
                },
              ),
            ),
          ],
        ),
        if (note != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: GestureDetector(
              onTap: () => _note(store),
              child: Transform.rotate(
                angle: -0.01,
                child: Text('✎ $note', style: BookText.hand(size: 20, color: BookColors.slate)),
              ),
            ),
          ),
        const SizedBox(height: 6),
        Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 2,
          children: [
            IconButton(
              tooltip: widget.speaking ? 'Arrêter la lecture' : 'Écouter la page',
              onPressed: widget.onSpeak,
              icon: Icon(widget.speaking ? Icons.stop_circle_outlined : Icons.volume_up_outlined, size: 21),
              color: BookColors.inkSoft,
            ),
            if (!widget.mine)
              IconButton(
                tooltip: 'Note de marge',
                onPressed: () => _note(store),
                icon: const Icon(Icons.sticky_note_2_outlined, size: 21),
                color: BookColors.inkSoft,
              ),
            if (widget.onCompare != null)
              IconButton(
                tooltip: 'Comparer avec ma page',
                onPressed: widget.onCompare,
                icon: const Icon(Icons.compare_outlined, size: 21),
                color: BookColors.inkSoft,
              ),
            IconButton(
              tooltip: 'Copier ou partager',
              onPressed: _share,
              icon: const Icon(Icons.ios_share_rounded, size: 20),
              color: BookColors.inkSoft,
            ),
            if (widget.mine) ...[
              TextButton.icon(
                onPressed: _delete,
                icon: const Icon(Icons.delete_outline_rounded, size: 19),
                label: const Text('Arracher'),
              ),
              OutlinedButton.icon(
                onPressed: () => context.openWriter(answer.questionId),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Réécrire'),
              ),
            ],
          ],
        ),
      ],
    );

    return Padding(
      padding: EdgeInsets.only(bottom: widget.mine ? 0 : 26),
      child: AnimatedBuilder(
        animation: _tear,
        child: body,
        builder: (context, child) {
          final t = Curves.easeIn.transform(_tear.value);
          if (t == 0) return child!;
          return ClipPath(
            clipper: _TornEdgeClipper(t),
            child: Transform(
              transform: Matrix4.identity()
                ..translateByDouble(0.0, t * 500, 0, 1)
                ..rotateZ(t * 0.25),
              child: Opacity(opacity: (1 - t).clamp(0, 1), child: child),
            ),
          );
        },
      ),
    );
  }
}

/// Bord dentelé de la page qu'on arrache.
class _TornEdgeClipper extends CustomClipper<Path> {
  _TornEdgeClipper(this.t);

  final double t;

  @override
  Path getClip(Size size) {
    final path = Path()..moveTo(0, 0);
    const teeth = 18;
    for (var i = 0; i <= teeth; i++) {
      path.lineTo(size.width * i / teeth, (i.isEven ? 0 : 8) * t);
    }
    path
      ..lineTo(size.width, size.height * 2)
      ..lineTo(0, size.height * 2)
      ..close();
    return path;
  }

  @override
  bool shouldReclip(_TornEdgeClipper oldClipper) => oldClipper.t != t;
}

/// Coin de page : replié quand la page est en signet.
class _DogEar extends StatelessWidget {
  const _DogEar({required this.folded, required this.color, required this.onTap});

  final bool folded;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: folded ? 'Retirer le signet' : 'Mettre en signet',
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Align(
            alignment: Alignment.topRight,
            child: AnimatedContainer(
              duration: BookMotion.scaled(const Duration(milliseconds: 260)),
              curve: Curves.easeOutBack,
              width: folded ? 34 : 22,
              height: folded ? 34 : 22,
              child: CustomPaint(painter: _DogEarPainter(folded, color)),
            ),
          ),
        ),
      ),
    );
  }
}

class _DogEarPainter extends CustomPainter {
  _DogEarPainter(this.folded, this.color);

  final bool folded;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final flap = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    if (!folded) {
      canvas.drawPath(
        Path()
          ..moveTo(0, 0)
          ..lineTo(size.width, 0)
          ..lineTo(size.width, size.height)
          ..close(),
        Paint()..color = BookColors.paperShade.withValues(alpha: 0.7),
      );
      canvas.drawLine(
        Offset.zero,
        Offset(size.width, size.height),
        Paint()
          ..color = BookColors.paperEdge
          ..strokeWidth = 1,
      );
      return;
    }
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width, size.height)
        ..close(),
      Paint()..color = BookColors.paper,
    );
    canvas.drawShadow(flap, Colors.black, 3, false);
    canvas.drawPath(
      flap,
      Paint()
        ..shader = LinearGradient(
          colors: [Color.lerp(color, Colors.white, 0.3)!, color],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_DogEarPainter oldDelegate) => oldDelegate.folded != folded || oldDelegate.color != color;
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
      painter: text.trim().length < 60 ? null : _IlluminationPainter(color, MediaQuery.textScalerOf(context).scale(style.fontSize ?? 16) * (style.height ?? 1.5)),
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
  bool shouldRepaint(_IlluminationPainter oldDelegate) => oldDelegate.color != color || oldDelegate.lineHeight != lineHeight;
}

/// Même question, deux regards : sa page et celle d'un proche côte à côte.
class _SideBySide extends StatelessWidget {
  const _SideBySide({required this.mine, required this.other, required this.library, required this.color, required this.onClose});

  final Answer mine;
  final Answer other;
  final Library library;
  final Color color;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    Widget column(Answer a, String who) => Expanded(
          child: PaperSheet(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    PersonAvatar(person: library.person(a.userId), size: 26),
                    const SizedBox(width: 8),
                    Expanded(child: Text(who, style: BookText.body(size: 14.5).copyWith(fontWeight: FontWeight.w600))),
                  ],
                ),
                const SizedBox(height: 10),
                Text(a.text, style: BookText.prose(size: 15)),
              ],
            ),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: SectionLabel('Deux regards', color: BookColors.deepen(color, 0.3))),
            TextButton.icon(onPressed: onClose, icon: const Icon(Icons.close_rounded, size: 18), label: const Text('Fermer')),
          ],
        ),
        const SizedBox(height: 8),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              column(mine, 'Toi'),
              const SizedBox(width: 10),
              column(other, library.person(other.userId).displayName),
            ],
          ),
        ),
      ],
    );
  }
}

/// Page vierge réglée qui invite à écrire.
class _BlankPage extends StatelessWidget {
  const _BlankPage({required this.questionId, required this.color});

  final int questionId;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return PaperSheet(
      padding: EdgeInsets.zero,
      onTap: () => context.openWriter(questionId),
      child: CustomPaint(
        painter: RuledLinesPainter(lineHeight: 30, topOffset: 8, marginColor: color, marginX: 22),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(36, 22, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text('Cette page t\'attend…', style: BookText.prose(size: 19, color: BookColors.inkSoft))),
                  Transform.rotate(angle: 0.6, child: const Icon(Icons.edit, color: BookColors.goldLight, size: 34)),
                ],
              ),
              const SizedBox(height: 30),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: () => context.openWriter(questionId),
                  icon: const Icon(Icons.edit_outlined, size: 19),
                  label: const Text('Écrire ma page'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
