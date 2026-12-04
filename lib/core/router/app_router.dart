import 'package:go_router/go_router.dart';

import '../../ui/screens/archives_screen.dart';
import '../../ui/screens/chapter_screen.dart';
import '../../ui/screens/families_screen.dart';
import '../../ui/screens/family_detail_screen.dart';
import '../../ui/screens/home_screen.dart';
import '../../ui/screens/profile_screen.dart';
import '../../ui/screens/question_screen.dart';
import '../../ui/screens/shell_screen.dart';
import '../../ui/screens/write_screen.dart';
import 'keys.dart';
import 'page_turn.dart';

int _id(GoRouterState state, String key) => int.tryParse(state.pathParameters[key] ?? '') ?? -1;

/// Pages de détail disponibles depuis chaque marque-page.
List<RouteBase> _detailRoutes() => [
      GoRoute(
        path: 'chapitre/:categoryId',
        pageBuilder: (context, state) => pageTurnPage(state, ChapterScreen(categoryId: _id(state, 'categoryId'))),
      ),
      GoRoute(
        path: 'question/:questionId',
        pageBuilder: (context, state) => pageTurnPage(state, QuestionScreen(questionId: _id(state, 'questionId'))),
      ),
      GoRoute(
        path: 'famille/:familyId',
        pageBuilder: (context, state) => pageTurnPage(state, FamilyDetailScreen(familyId: _id(state, 'familyId'))),
      ),
      GoRoute(
        path: 'lecteur/:userId',
        pageBuilder: (context, state) => pageTurnPage(state, ProfileScreen(userId: _id(state, 'userId'))),
      ),
    ];

StatefulShellBranch _branch(String path, GoRouterWidgetBuilder builder) => StatefulShellBranch(
      routes: [
        GoRoute(
          path: path,
          pageBuilder: (context, state) => NoTransitionPage(key: state.pageKey, child: builder(context, state)),
          routes: _detailRoutes(),
        ),
      ],
    );

final appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/accueil',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) => ShellScreen(navigationShell: navigationShell),
      branches: [
        _branch('/accueil', (context, state) => const HomeScreen()),
        _branch('/archives', (context, state) => const ArchivesScreen()),
        _branch('/familles', (context, state) => const FamiliesScreen()),
        _branch('/profil', (context, state) => const ProfileScreen()),
      ],
    ),
    GoRoute(
      path: '/ecrire/:questionId',
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) => pageTurnPage(state, WriteScreen(questionId: _id(state, 'questionId'))),
    ),
  ],
);
