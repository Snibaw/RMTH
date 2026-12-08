
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/navigation.dart';
import '../../core/services/book_feedback.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../state/local_store.dart';
import '../../state/outbox.dart';
import '../../state/providers.dart';
import '../widgets/avatars.dart';
import '../widgets/book_dialogs.dart';
import '../widgets/book_page.dart';
import '../widgets/memory_card.dart';
import '../widgets/page_social.dart';
import '../widgets/page_swipe.dart';
import '../widgets/ornaments.dart';
import '../widgets/paper.dart';
import '../widgets/papy.dart';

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
  UserId? _compareWith;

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
      // Une capsule qui s'ouvre sous nos yeux : le sceau de cire craque.
      final store = ref.read(localStoreProvider);
      final opened = widget.library
          .othersAnswersFor(widget.question.id)
          .any((a) => a.sealedUntil != null && !a.isSealed && isNewAnswer(a, store));
      if (opened) {
        BookFeedback.play(BookSound.wax);
        // Le papy, ému, accompagne l'ouverture.
        showBookToast('Une capsule vient de s\'ouvrir.', leading: const Papy(size: 40, mood: PapyMood.moved));
      }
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

    final waiting = ref.watch(outboxProvider).pendingFor(question.id);
    final turner = PageTurnerBar(
      color: color,
      onPrevious: previous == null ? null : () => _goTo(previous, back: true),
      onNext: next == null ? null : () => _goTo(next, back: false),
    );
    final children = <Widget>[
        ChapterLabel(chapter, suffix: 'PAGE $page', color: color),
        const SizedBox(height: 10),
        Text(question.fullTitle, style: BookText.display(size: 30)),
        if (question.isCustom)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                const Icon(Icons.forum_outlined, size: 18, color: BookColors.leather),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    question.askerId == question.targetId
                        ? 'Une question que ${library.person(question.targetId!).displayName} s\'est posée'
                        : 'Question de ${library.person(question.askerId!).displayName} pour ${library.person(question.targetId!).displayName}',
                    style: BookText.caption(size: 14),
                  ),
                ),
                if (question.askerId == library.me.id || question.targetId == library.me.id)
                  IconButton(
                    tooltip: 'Retirer cette question',
                    icon: const Icon(Icons.delete_outline_rounded, size: 20, color: BookColors.inkFaint),
                    onPressed: () async {
                      final ok = await showBookConfirm(
                        context,
                        title: 'Retirer cette question ?',
                        message: 'La question et ses réponses disparaîtront du livre.',
                        confirmLabel: 'Retirer',
                        destructive: true,
                      );
                      if (!ok) return;
                      final done = await runBookAction(() async {
                        await ref.read(bookActionsProvider).deleteCustomQuestion(question.customId);
                        return 'Question retirée.';
                      });
                      if (done && context.mounted) context.pop();
                    },
                  ),
              ],
            ),
          ),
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
        if (waiting != null) _WaitingPage(page: waiting, color: color),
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
        else if (waiting == null)
          _BlankPage(questionId: question.id, color: color, library: library),
    ];
    // Sur une tablette en paysage : double page, la question et ma page à gauche, la famille à droite.
    final family = <Widget>[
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
        PageFooter(page),
    ];

    final spread = MediaQuery.sizeOf(context).width >= 900;
    final Widget content;
    if (spread) {
      content = Column(
        children: [
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: BookPage(
                    backLabel: category?.title ?? 'Retour',
                    tint: category?.pageColor,
                    onRefresh: () => refreshBook(ref),
                    children: children,
                  ),
                ),
                // La reliure entre les deux pages.
                Container(
                  width: 18,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      Colors.transparent,
                      BookColors.leatherDark.withValues(alpha: 0.16),
                      Colors.transparent,
                    ]),
                  ),
                ),
                Expanded(
                  child: BookPage(
                    tint: category?.pageColor,
                    onRefresh: () => refreshBook(ref),
                    padding: const EdgeInsets.fromLTRB(22, 70, 26, 28),
                    children: family.isEmpty ? const [SizedBox.shrink()] : family,
                  ),
                ),
              ],
            ),
          ),
          ColoredBox(color: category?.pageColor ?? BookColors.paper, child: turner),
        ],
      );
    } else {
      content = BookPage(
        backLabel: category?.title ?? 'Retour',
        tint: category?.pageColor,
        onRefresh: () => refreshBook(ref),
        bottom: turner,
        children: [...children, ...family],
      );
    }

    // Glisser vers la gauche : page suivante ; vers la droite : page précédente.
    return HorizontalPageSwipe(
      onNext: next == null ? null : () => _goTo(next, back: false),
      onPrevious: previous == null ? null : () => _goTo(previous, back: true),
      child: content,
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
    // Un bruit de papier qu'on déchire donne du poids au geste.
    BookFeedback.play(BookSound.tear);
    if (BookMotion.full) await _tear.forward();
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

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(localStoreProvider);
    final answer = widget.answer;
    final library = widget.library;
    final author = library.person(answer.userId);
    final note = store.marginNote(answer.id);
    final question = library.question(answer.questionId);

    final sheet = Container(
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
            if (answer.isVoiceOnly)
              _ToldAloudLabel(color: widget.color)
            else
              IlluminatedDropCap(text: answer.text, style: BookText.prose(size: widget.mine ? 17.5 : 16.5), color: widget.color),
            AnswerMeta(answer: answer, library: library),
            AnswerMedia(answerId: answer.id),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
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
    );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        sheet,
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
            if (!answer.isVoiceOnly)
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
            if (widget.mine) ...[
              TextButton.icon(
                onPressed: _delete,
                icon: const Icon(Icons.delete_outline_rounded, size: 19),
                label: const Text('Arracher'),
              ),
              OutlinedButton.icon(
                onPressed: () => library.me.isManaged
                    ? context.push('/ecrire/${answer.questionId}?pour=${library.me.id}')
                    : context.openWriter(answer.questionId),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Réécrire'),
              ),
            ],
          ],
        ),
        PageSocial(answer: answer, library: library),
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
              Expanded(child: Text('En attente d\'envoi', style: BookText.label(size: 12, color: BookColors.leather))),
              TextButton(
                onPressed: () async {
                  final sent = await ref.read(outboxProvider).flush();
                  showBookToast(sent > 0 ? 'Ta page est partie dans le livre.' : 'Toujours pas de réseau : on réessaiera tout seuls.');
                },
                child: const Text('Réessayer'),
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
            'Ta page est gardée sur ce téléphone et partira toute seule dès que la connexion reviendra.',
            style: BookText.caption(size: 13.5),
          ),
        ],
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
class _BlankPage extends ConsumerWidget {
  const _BlankPage({required this.questionId, required this.color, required this.library});

  final int questionId;
  final Color color;
  final Library library;

  Future<void> _setSkipped(WidgetRef ref, bool skipped) => runBookAction(
        () async {
          await ref.read(bookActionsProvider).setSkipped(questionId, skipped);
          return null;
        },
        successFallback: skipped
            ? 'Question mise de côté : elle compte comme faite pour toi.'
            : 'La question est de nouveau à écrire.',
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final skipped = library.isSkippedByMe(questionId);
    // « Pas concerné » : seulement pour les questions du catalogue, dans son propre livre.
    final canSkip = questionId > 0 && !library.me.isManaged;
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
                      skipped ? 'Tu n\'es pas concerné par cette question.' : 'Cette page t\'attend…',
                      style: BookText.prose(size: 19, color: BookColors.inkSoft),
                    ),
                  ),
                  Transform.rotate(
                    angle: skipped ? 0 : 0.6,
                    child: Icon(skipped ? Icons.do_not_disturb_on_outlined : Icons.edit, color: BookColors.goldLight, size: 34),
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
                  if (canSkip && !skipped)
                    TextButton(
                      onPressed: () => _setSkipped(ref, true),
                      child: const Text('Je ne suis pas concerné'),
                    ),
                  if (skipped)
                    TextButton(
                      onPressed: () => _setSkipped(ref, false),
                      child: const Text('Finalement, je suis concerné'),
                    ),
                  FilledButton.icon(
                    onPressed: () => context.openWriter(questionId),
                    icon: const Icon(Icons.edit_outlined, size: 19),
                    label: const Text('Écrire ma page'),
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
