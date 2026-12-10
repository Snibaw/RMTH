import 'dart:io' show File;
import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:raconte_moi_ton_histoire/core/services/book_pdf.dart';
import 'package:raconte_moi_ton_histoire/data/models/book_layout.dart';
import 'package:raconte_moi_ton_histoire/data/models/models.dart';

BookContent _content() {
  const me = Person(id: 'u1', firstname: 'Jeanne');
  const family = Family(id: 7, name: 'Martin', ownerId: 'u1', members: [me]);
  final long = List.filled(60, 'Le bruit du moulin derrière la maison de mes grands-parents, à Saint-Agrève.').join(' ');
  BookAnswer answer(int id, String text) => BookAnswer(
        answer: Answer(id: id, questionId: id, userId: 'u1', text: text),
        author: me,
        photos: const [],
        postits: [PageComment(id: id, answerId: id, userId: 'u1', text: 'Et moi je me souviens du chien !')],
      );
  return BookContent(
    family: family,
    authors: const [me],
    chapters: [
      BookChapter(
        category: const Category(id: 1, title: 'L\'enfance', color: Color(0xFFF28FA2)),
        questions: [
          BookQuestion(question: const Question(id: 1, shortTitle: 'Souvenir', fullTitle: 'Ton premier souvenir ?', categoryId: 1), answers: [answer(1, 'Court.')]),
          BookQuestion(question: const Question(id: 2, shortTitle: 'Maison', fullTitle: 'Ta maison d\'enfance', categoryId: 1), answers: [answer(2, long)]),
        ],
      ),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('les réglages du livre se relisent à l\'identique', () {
    final l = BookLayout(coverModel: CoverModel.framed, coverColor: 2, title: 'Nous', hidden: {'a:3'}, gaps: {'q:1': 3}, photoSizes: {'m:x': 0})
      ..chapterOrder = [4, 1]
      ..questionOrder = {1: [2, 1]}
      ..showDates = true;
    final back = BookLayout.fromJson(l.toJson());
    expect(back.toJson(), l.toJson());
    expect(BookLayout.fromJson({}).coverModel, CoverModel.tree);
  });

  test('masquer toutes les réponses retire la question du livre', () {
    final content = _content();
    final layout = BookLayout(hidden: {'a:1'});
    expect(content.printed(layout).single.questions.length, 1);
    expect(content.titleOf(layout), 'Le livre des Martin');
  });

  test('le PDF se fabrique, avec un long texte sur plusieurs pages', () async {
    final bytes = await BookPdf(content: _content(), layout: BookLayout(), photoBytes: (_) async => null).build();
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(10000));
    if (const bool.fromEnvironment('PDF_OUT')) await File('/tmp/livre.pdf').writeAsBytes(bytes);
  });
}
