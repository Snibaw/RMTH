import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Family;
import 'package:go_router/go_router.dart';

import '../../core/router/page_turn.dart';
import '../../core/services/book_feedback.dart';
import '../../core/theme/book_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/library.dart';
import '../../data/models/models.dart';
import '../../state/providers.dart';
import '../widgets/avatars.dart';
import '../widgets/book_page.dart';
import '../widgets/ornaments.dart';
import '../widgets/paper.dart';
import '../widgets/wide_layout.dart';
import 'question_screen.dart' show IlluminatedDropCap;
import '../../core/i18n/i18n.dart';

/// Lecture suivie d'un volume de famille : toutes ses pages, dans l'ordre du livre,
/// qu'on tourne au doigt (glisser vers la gauche pour avancer, vers la droite pour revenir).
class FamilyReaderScreen extends ConsumerWidget {
  const FamilyReaderScreen({super.key, required this.familyId});

  final int familyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: AsyncBook<Library>(
        value: ref.watch(libraryProvider),
        backLabel: tr('Le livre'),
        builder: (library) {
          final family = library.family(familyId);
          final pages = family == null ? const <Answer>[] : library.familyBook(familyId);
          if (family == null || pages.isEmpty) {
            return BookPage(backLabel: tr('Le livre'), children: [EmptyNote(tr('Ce volume n\'a pas encore de pages.'))]);
          }
          final reader = _Reader(family: family, pages: pages, library: library);
          // Grand écran (site web) : le livre garde une largeur de page, posé sur le papier.
          return isWideLayout(context) ? PaperBackground(child: ReadableWidth(child: reader)) : reader;
        },
      ),
    );
  }
}

class _Reader extends StatefulWidget {
  const _Reader({required this.family, required this.pages, required this.library});

  final Family family;
  final List<Answer> pages;
  final Library library;

  @override
  State<_Reader> createState() => _ReaderState();
}

class _ReaderState extends State<_Reader> with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  int _index = 0;

  /// +1 : la page courante part vers la gauche ; -1 : la page précédente revient par la gauche.
  int _direction = 0;

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  bool get _canForward => _index < widget.pages.length - 1;
  bool get _canBack => _index > 0;

  void _start(int direction) {
    if (_turn.isAnimating) return;
    if (direction > 0 && !_canForward) return;
    if (direction < 0 && !_canBack) return;
    setState(() => _direction = direction);
    _turn.value = 0;
  }

  void _update(DragUpdateDetails d, double width) {
    if (_direction == 0) {
      final dx = d.primaryDelta ?? 0;
      if (dx == 0) return;
      _start(dx < 0 ? 1 : -1);
      if (_direction == 0) return;
    }
    final delta = (d.primaryDelta ?? 0) / width;
    _turn.value = (_turn.value + (_direction > 0 ? -delta : delta) * 1.1).clamp(0.0, 1.0);
  }

  Future<void> _end(DragEndDetails d) async {
    if (_direction == 0) return;
    final v = d.primaryVelocity ?? 0;
    final fling = _direction > 0 ? v < -400 : v > 400;
    if (fling || _turn.value > 0.45) {
      await _finish();
    } else {
      await _turn.animateBack(0, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
      if (mounted) setState(() => _direction = 0);
    }
  }

  Future<void> _finish() async {
    BookFeedback.play(BookSound.page);
    if (BookMotion.none) {
      _turn.value = 1;
    } else {
      await _turn.animateTo(1, duration: const Duration(milliseconds: 320), curve: Curves.easeOut);
    }
    if (!mounted) return;
    setState(() {
      _index += _direction;
      _direction = 0;
      _turn.value = 0;
    });
  }

  Future<void> _tapTurn(int direction) async {
    _start(direction);
    if (_direction == 0) return;
    await _finish();
  }

  @override
  Widget build(BuildContext context) {
    final pages = widget.pages;
    return PaperBackground(
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 18, 0),
              child: Row(
                children: [
                  IconButton(
                    tooltip: tr('Refermer le livre'),
                    onPressed: () => context.pop(),
                    icon: const Icon(Icons.close_rounded, color: BookColors.inkSoft),
                  ),
                  Expanded(
                    child: Text(
                      widget.family.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BookText.heading(size: 20),
                    ),
                  ),
                  Text('${_index + 1} / ${pages.length}', style: BookText.label(size: 12, color: BookColors.inkSoft)),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = constraints.biggest;
                  return GestureDetector(
                    onHorizontalDragUpdate: (d) => _update(d, size.width),
                    onHorizontalDragEnd: _end,
                    child: AnimatedBuilder(
                      animation: _turn,
                      builder: (context, _) {
                        final p = _turn.value;
                        if (_direction == 0) return _page(_index);
                        if (_direction > 0) {
                          final curl = PageCurl(size, p);
                          return Stack(
                            fit: StackFit.expand,
                            children: [
                              _page(_index + 1),
                              ClipPath(clipper: _InverseClipper(curl), child: _page(_index)),
                              IgnorePointer(child: CustomPaint(painter: CurlPainter(curl))),
                            ],
                          );
                        }
                        final curl = PageCurl(size, 1 - p);
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            _page(_index),
                            ClipPath(clipper: _InverseClipper(curl), child: _page(_index - 1)),
                            IgnorePointer(child: CustomPaint(painter: CurlPainter(curl))),
                          ],
                        );
                      },
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Row(
                children: [
                  TextButton.icon(
                    onPressed: _canBack ? () => _tapTurn(-1) : null,
                    icon: const Icon(Icons.chevron_left_rounded),
                    label: Text(tr('Précédente')),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _canForward ? () => _tapTurn(1) : null,
                    icon: Text(tr('Suivante')),
                    label: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _page(int i) {
    final answer = widget.pages[i];
    final library = widget.library;
    final question = library.question(answer.questionId);
    final category = question == null ? null : library.categoryOf(question);
    final chapter = question == null ? 0 : library.chapterNumber(question.categoryId);
    final color = category?.color ?? BookColors.chapter(chapter - 1);
    final author = library.person(answer.userId);
    final newChapter = i == 0 || library.question(widget.pages[i - 1].questionId)?.categoryId != question?.categoryId;

    return ColoredBox(
      color: category?.pageColor == null ? BookColors.paper : Color.lerp(BookColors.paper, category!.pageColor, 0.07)!,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(28, 18, 24, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (newChapter && category != null) ...[
              Center(child: ChapterLabel(chapter, color: color)),
              const SizedBox(height: 6),
              Center(child: Text(category.title, style: BookText.display(size: 30))),
              const OrnamentDivider(padding: EdgeInsets.symmetric(vertical: 14, horizontal: 50)),
            ],
            Text(question?.fullTitle ?? '', style: BookText.question(size: 22)),
            const SizedBox(height: 12),
            Row(
              children: [
                PersonAvatar(person: author, size: 30),
                const SizedBox(width: 10),
                Expanded(child: Text(author.displayName, style: BookText.body(size: 15).copyWith(fontWeight: FontWeight.w600))),
                Text(formatFrenchDate(answer.lastUpdated), style: BookText.caption(size: 13)),
              ],
            ),
            const SizedBox(height: 16),
            IlluminatedDropCap(text: answer.text, style: BookText.prose(size: 17), color: color),
            const SizedBox(height: 20),
            Center(child: Text('—  ${i + 1}  —', style: BookText.caption(size: 14, color: BookColors.inkFaint))),
          ],
        ),
      ),
    );
  }
}

class _InverseClipper extends CustomClipper<Path> {
  _InverseClipper(this.curl);

  final PageCurl curl;

  @override
  Path getClip(Size size) => Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), curl.revealed);

  @override
  bool shouldReclip(_InverseClipper oldClipper) => oldClipper.curl.p != curl.p;
}
