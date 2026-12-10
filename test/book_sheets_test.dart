import 'dart:ui' show Color;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raconte_moi_ton_histoire/data/models/book_layout.dart';
import 'package:raconte_moi_ton_histoire/data/models/models.dart';
import 'package:raconte_moi_ton_histoire/ui/screens/print_book/book_sheets.dart';

void main() {
  testWidgets('les pages du livre se dessinent sans débordement', (tester) async {
    const me = Person(id: 'u1', firstname: 'Jeanne');
    final chapter = BookChapter(
      category: const Category(id: 1, title: 'L\'enfance', color: Color(0xFFF28FA2)),
      questions: [
        BookQuestion(
          question: const Question(id: 1, shortTitle: 'Souvenir', fullTitle: 'Ton premier souvenir ?', categoryId: 1),
          answers: [
            BookAnswer(
              answer: Answer(id: 1, questionId: 1, userId: 'u1', text: List.filled(80, 'Le moulin.').join(' ')),
              author: me,
              photos: const [],
              postits: const [PageComment(id: 3, answerId: 1, userId: 'u1', text: 'Et le chien !')],
            ),
            BookAnswer(answer: const Answer(id: 2, questionId: 1, userId: 'u1', text: 'Court.'), author: me, photos: const [], postits: const []),
          ],
        ),
      ],
    );
    String? selected;
    for (final model in CoverModel.values) {
      final layout = BookLayout(coverModel: model, hidden: {'a:2', 'c:9'});
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                CoverSheet(scale: 0.8, layout: layout, title: 'Le livre des Martin', names: 'Jeanne et Henri', selected: selected, onSelect: (v) => selected = v),
                const TitleSheet(scale: 0.8, title: 'Le livre des Martin', subtitle: 'Souvenirs', names: 'Jeanne', printedOn: 'Imprimé en décembre 2026'),
                TocSheet(scale: 0.8, chapters: [chapter]),
                ChapterSheet(scale: 0.8, number: 1, chapter: chapter, subtitle: '1 question, 2 réponses.'),
                QuestionSheet(
                  scale: 0.8,
                  chapter: chapter,
                  question: chapter.questions.first,
                  layout: layout,
                  selected: 'a:1',
                  onSelect: (_) {},
                  onHide: (_) {},
                  authorOf: (_) => 'Jeanne',
                ),
              ],
            ),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
    }
    expect(find.textContaining('masquée (non imprimée)'), findsOneWidget);
  });
}
