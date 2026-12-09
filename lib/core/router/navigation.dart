import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'routes.dart';

/// Ouvre les pages de détail dans l'onglet (marque-page) courant, pour garder la pile de chaque onglet.
extension BookNavigation on BuildContext {
  String get _branchRoot {
    final segments = GoRouterState.of(this).uri.pathSegments;
    return segments.isEmpty ? '/accueil' : '/${segments.first}';
  }

  void openChapter(int categoryId) => push('$_branchRoot/chapitre/$categoryId');

  void openQuestion(int questionId) => push('$_branchRoot/question/$questionId');

  void openFamily(int familyId) => push('$_branchRoot/famille/$familyId');

  void openReader(String userId) => push('$_branchRoot/lecteur/$userId');

  /// Tous les souvenirs d'un proche, sur une page à part.
  void openMemoriesOf(String userId) => push('$_branchRoot/souvenirs/$userId');

  Future<void> openWriter(int questionId) => push<void>(Routes.write(questionId));
}
