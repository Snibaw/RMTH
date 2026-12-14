import 'package:flutter/material.dart';

import '../../../core/theme/book_theme.dart';
import '../../../data/models/book_layout.dart';
import '../../../core/i18n/i18n.dart';

/// Toutes les pages du livre, rangées par chapitre : on glisse une question (même vers un autre
/// chapitre), on monte ou descend un chapitre, on masque d'un geste. Toucher une question
/// referme la liste et fait défiler le livre jusqu'à sa page.
class BookPlanScreen extends StatefulWidget {
  const BookPlanScreen({super.key, required this.content, required this.layout, required this.onChanged});

  final BookContent content;
  final BookLayout layout;
  final VoidCallback onChanged;

  @override
  State<BookPlanScreen> createState() => _BookPlanScreenState();
}

/// Une ligne de la liste : un titre de chapitre ou une question.
class _Row {
  _Row.chapter(this.chapter) : question = null;
  _Row.question(this.chapter, this.question);

  final BookChapter chapter;
  final BookQuestion? question;

  bool get isChapter => question == null;
}

class _BookPlanScreenState extends State<BookPlanScreen> {
  late List<_Row> _rows = _rowsFromContent();

  List<_Row> _rowsFromContent() => [
        for (final c in widget.content.chapters) ...[
          _Row.chapter(c),
          for (final q in c.questions) _Row.question(c, q),
        ],
      ];

  BookLayout get _layout => widget.layout;

  /// Recalcule l'ordre des chapitres et des questions à partir des lignes.
  void _commit() {
    final chapterOrder = <int>[];
    final questions = <int, List<int>>{};
    int? current;
    for (final r in _rows) {
      if (r.isChapter) {
        current = r.chapter.category.id;
        chapterOrder.add(current);
        questions[current] = [];
      } else if (current != null) {
        questions[current]!.add(r.question!.question.id);
      }
    }
    _layout.chapterOrder = chapterOrder;
    _layout.questionOrder = questions;
    widget.onChanged();
  }

  void _reorder(int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex -= 1;
    setState(() {
      final row = _rows.removeAt(oldIndex);
      // Une question lâchée tout en haut va dans le premier chapitre.
      _rows.insert(newIndex == 0 ? 1 : newIndex, row);
    });
    _commit();
  }

  /// Monte ou descend un chapitre entier (avec ses questions).
  void _moveChapter(int rowIndex, int direction) {
    final starts = [for (var i = 0; i < _rows.length; i++) if (_rows[i].isChapter) i];
    final pos = starts.indexOf(rowIndex);
    final target = pos + direction;
    if (pos < 0 || target < 0 || target >= starts.length) return;
    List<_Row> block(int p) => _rows.sublist(starts[p], p + 1 < starts.length ? starts[p + 1] : _rows.length);
    final blocks = [for (var p = 0; p < starts.length; p++) block(p)];
    final moved = blocks.removeAt(pos);
    blocks.insert(target, moved);
    setState(() => _rows = [for (final b in blocks) ...b]);
    _commit();
  }

  void _toggle(String key) {
    setState(() => _layout.hidden.contains(key) ? _layout.hidden.remove(key) : _layout.hidden.add(key));
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final questions = _rows.where((r) => !r.isChapter).length;
    final shown = _rows.where((r) => !r.isChapter && BookContent.isPrinted(r.question!, _layout)).length;
    return Scaffold(
      backgroundColor: BookColors.paperLight,
      appBar: AppBar(
        backgroundColor: BookColors.paper,
        title: Text(tr('Toutes les pages'), style: BookText.heading(size: 20)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 6),
            child: Text(
              tr('{0} questions imprimées sur {1}. Glisse une question par sa poignée pour la changer de place, même dans un autre chapitre.', [shown, questions]),
              style: BookText.caption(),
            ),
          ),
          Expanded(
            child: ReorderableListView.builder(
              buildDefaultDragHandles: false,
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 30),
              itemCount: _rows.length,
              onReorder: _reorder,
              itemBuilder: (context, i) {
                final r = _rows[i];
                if (r.isChapter) {
                  final first = _rows.indexWhere((x) => x.isChapter) == i;
                  final last = _rows.lastIndexWhere((x) => x.isChapter) == i;
                  return Container(
                    key: ValueKey('c${r.chapter.category.id}'),
                    margin: const EdgeInsets.only(top: 12),
                    decoration: BoxDecoration(
                      color: BookColors.paper,
                      border: Border(left: BorderSide(color: r.chapter.color, width: 6)),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      children: [
                        const SizedBox(width: 12),
                        Expanded(child: Text(r.chapter.category.title, style: BookText.heading(size: 17))),
                        IconButton(tooltip: tr('Monter le chapitre'), onPressed: first ? null : () => _moveChapter(i, -1), icon: const Icon(Icons.arrow_upward_rounded)),
                        IconButton(tooltip: tr('Descendre le chapitre'), onPressed: last ? null : () => _moveChapter(i, 1), icon: const Icon(Icons.arrow_downward_rounded)),
                      ],
                    ),
                  );
                }
                final q = r.question!;
                final hidden = !BookContent.isPrinted(q, _layout);
                final answers = q.answers.where((a) => !_layout.isHidden(a.key)).length;
                return Material(
                  key: ValueKey('q${q.question.id}'),
                  color: Colors.transparent,
                  child: ListTile(
                    contentPadding: const EdgeInsets.only(left: 4, right: 0),
                    leading: ReorderableDragStartListener(
                      index: i,
                      child: const Padding(
                        padding: EdgeInsets.all(10),
                        child: Icon(Icons.drag_indicator_rounded, color: BookColors.inkFaint),
                      ),
                    ),
                    title: Text(
                      q.question.fullTitle,
                      style: BookText.body(size: 15, color: hidden ? BookColors.inkFaint : BookColors.ink).copyWith(
                        decoration: hidden ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    subtitle: Text(
                      hidden ? tr('Masquée dans le livre') : tr('{0} réponse{1}', [answers, answers > 1 ? 's' : '']),
                      style: BookText.caption(size: 12.5),
                    ),
                    onTap: () => Navigator.pop(context, q.key),
                    trailing: IconButton(
                      tooltip: _layout.isHidden(q.key) ? tr('Afficher dans le livre') : tr('Masquer dans le livre'),
                      onPressed: () => _toggle(q.key),
                      icon: Icon(
                        _layout.isHidden(q.key) ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                        color: _layout.isHidden(q.key) ? BookColors.inkFaint : BookColors.terracotta,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
