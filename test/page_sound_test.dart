import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:raconte_moi_ton_histoire/core/router/page_turn.dart';
import 'package:raconte_moi_ton_histoire/core/services/book_feedback.dart';

/// Chaque page qui tourne doit faire son bruit : en avançant (question, chapitre suivant),
/// en remplaçant la page (chapitre précédent) et en revenant en arrière.
void main() {
  testWidgets('le son de page joue à chaque page tournée, dans les deux sens', (tester) async {
    var turns = 0;
    BookFeedback.debugOnPlay = (sound) {
      if (sound == BookSound.page) turns++;
    };
    addTearDown(() => BookFeedback.debugOnPlay = null);

    final router = GoRouter(initialLocation: '/a', routes: [
      GoRoute(
        path: '/a',
        pageBuilder: (c, s) => NoTransitionPage(key: s.pageKey, child: const Text('A')),
        routes: [
          GoRoute(path: 'b', pageBuilder: (c, s) => pageTurnPage(s, const Text('B'))),
          GoRoute(path: 'c', pageBuilder: (c, s) => pageTurnPage(s, const Text('C'))),
        ],
      ),
    ]);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));

    router.push('/a/b');
    await tester.pumpAndSettle();
    expect(turns, 1, reason: 'page suivante');

    router.pushReplacement('/a/c', extra: {'back': true});
    await tester.pumpAndSettle();
    expect(turns, 2, reason: 'page précédente');

    router.pop();
    await tester.pumpAndSettle();
    expect(turns, 3, reason: 'retour');
  });
}
