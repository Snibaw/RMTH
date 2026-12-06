import 'package:flutter_test/flutter_test.dart';
import 'package:raconte_moi_ton_histoire/data/library.dart';
import 'package:raconte_moi_ton_histoire/data/models/models.dart';

void main() {
  const me = Person(id: 'u1', firstname: 'Jean', lastname: 'Dupont');
  const cousin = Person(id: 'u2', firstname: 'Léa', lastname: 'Martin');

  Library buildLibrary({List<Answer> answers = const []}) => Library(
        categories: const [
          Category(id: 10, title: 'Enfance'),
          Category(id: 20, title: 'Adolescence'),
        ],
        questions: const [
          Question(id: 100, shortTitle: 'Souvenir', fullTitle: 'Ton premier souvenir ?', categoryId: 10),
          Question(id: 101, shortTitle: 'Maison', fullTitle: 'Ta maison d\'enfance ?', categoryId: 10),
          Question(id: 200, shortTitle: 'Liberté', fullTitle: 'Un sentiment de liberté ?', categoryId: 20),
          Question(id: 999, shortTitle: 'Orpheline', fullTitle: 'Sans chapitre', categoryId: 77),
        ],
        answers: answers,
        families: const [
          Family(id: 5, name: 'Les Dupont', ownerId: 'u1', members: [me, cousin]),
        ],
        me: me,
      );

  test('les pages sont numérotées dans l\'ordre des chapitres et les questions orphelines ignorées', () {
    final library = buildLibrary();
    expect(library.totalPages, 3);
    expect(library.pageNumber(100), 1);
    expect(library.pageNumber(200), 3);
    expect(library.question(999), isNull);
    expect(library.chapterNumber(20), 2);
  });

  test('progression et réponses du lecteur', () {
    final library = buildLibrary(answers: [
      Answer(id: 1, questionId: 100, userId: 'u1', text: 'Un jardin', lastUpdated: DateTime(2026, 1, 1)),
      Answer(id: 2, questionId: 100, userId: 'u2', text: 'La mer', lastUpdated: DateTime(2026, 2, 1)),
      Answer(id: 3, questionId: 200, userId: 'u2', text: 'Le vélo', lastUpdated: DateTime(2026, 3, 1)),
    ]);
    expect(library.myPagesCount, 1);
    expect(library.myProgressIn(10), 0.5);
    expect(library.isWrittenByMe(200), isFalse);
    expect(library.othersAnswersFor(100).single.userId, 'u2');
    expect(library.authorsOf(100).map((p) => p.firstname), ['Jean', 'Léa']);
    expect(library.pagesInFamily(5), 3);
  });

  test('la question du jour n\'est jamais une page déjà écrite', () {
    final library = buildLibrary(answers: [
      const Answer(id: 1, questionId: 100, userId: 'u1', text: 'Un jardin'),
      const Answer(id: 2, questionId: 101, userId: 'u1', text: 'Une ferme'),
    ]);
    for (var day = 1; day <= 10; day++) {
      expect(library.dailyQuestion(DateTime(2026, 12, day))?.id, 200);
    }
  });

  test('la recherche ignore les accents et la casse', () {
    final library = buildLibrary(answers: [
      Answer(id: 1, questionId: 200, userId: 'u2', text: 'Mon premier Vélo rouge', lastUpdated: DateTime(2026, 3, 1)),
    ]);
    expect(library.search('velo').length, 1);
    expect(library.search('LÉA').length, 1);
    expect(library.search('voiture'), isEmpty);
  });
}
