import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../ui/screens/about_screen.dart';
import '../../ui/screens/admin_screen.dart';
import '../../ui/screens/archives_screen.dart';
import '../../ui/screens/chapter_screen.dart';
import '../../ui/screens/extra_screens.dart';
import '../../ui/screens/families_screen.dart';
import '../../ui/screens/family_reader_screen.dart';
import '../../ui/screens/print_book/print_book_screen.dart';
import '../../ui/screens/family_detail_screen.dart';
import '../../ui/screens/home_screen.dart';
import '../../ui/screens/invite_reader_screen.dart';
import '../../ui/screens/profile_screen.dart';
import '../../ui/screens/onboarding_screen.dart';
import '../../ui/screens/question_screen.dart';
import '../../ui/screens/reader_card_screen.dart';
import '../../ui/screens/scan_screen.dart';
import '../../ui/screens/settings_screen.dart';
import '../../ui/screens/shell_screen.dart';
import '../../ui/screens/write_screen.dart';
import '../../ui/widgets/gamification.dart' show ScrollRoll;
import 'keys.dart';
import 'page_turn.dart';
import 'routes.dart';
import '../../ui/screens/account/create_account_screen.dart';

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
        path: 'activite',
        pageBuilder: (context, state) => pageTurnPage(state, const ActivityScreen()),
      ),
      GoRoute(
        path: 'lecteur/:userId',
        pageBuilder: (context, state) => pageTurnPage(state, ProfileScreen(userId: state.pathParameters['userId'])),
      ),
      GoRoute(
        path: 'souvenirs/:userId',
        pageBuilder: (context, state) => pageTurnPage(state, PersonMemoriesScreen(userId: state.pathParameters['userId'] ?? '')),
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

/// Lien ouvert sans être connecté (QR d'une carte de lecteur) : repris juste après la connexion.
String? pendingLink;

/// Créé dans main.dart : la première ouverture commence par l'accueil de bienvenue.
late final GoRouter appRouter;

GoRouter createRouter({required String initialLocation}) => GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: initialLocation,
  // Sans livre ouvert (Google, e-mail ou démo), tout ramène à l'accueil de bienvenue (connexion).
  redirect: (context, state) {
    final signedIn = Supabase.instance.client.auth.currentUser != null;
    if (signedIn || state.matchedLocation == Routes.welcome) return null;
    if (state.matchedLocation.startsWith('/lecteur/')) pendingLink = state.uri.toString();
    return Routes.welcome;
  },
  routes: [
    GoRoute(
      path: Routes.welcome,
      pageBuilder: (context, state) => pageTurnPage(state, const OnboardingScreen()),
    ),
    GoRoute(
      path: Routes.settings,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) => pageTurnPage(state, const SettingsScreen()),
    ),
    GoRoute(
      path: Routes.reports,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) => pageTurnPage(state, const AdminScreen()),
      routes: [
        GoRoute(
          path: ':section',
          parentNavigatorKey: rootNavigatorKey,
          pageBuilder: (context, state) {
            final section = AdminSection.fromSlug(state.pathParameters['section']);
            return pageTurnPage(state, section == null ? const AdminScreen() : AdminSectionScreen(section: section));
          },
        ),
      ],
    ),
    GoRoute(
      path: Routes.createAccount,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) => pageTurnPage(state, const CreateAccountScreen()),
    ),
    GoRoute(
      path: Routes.about,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) => pageTurnPage(state, const AboutScreen()),
    ),
    GoRoute(
      path: Routes.trash,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) => pageTurnPage(state, const TrashScreen()),
    ),
    GoRoute(
      path: Routes.readerCard,
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) => pageTurnPage(state, const ReaderCardScreen()),
    ),
    GoRoute(
      path: Routes.scanner,
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const ScanScreen(),
    ),
    GoRoute(
      path: '/lecteur/:code',
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) => pageTurnPage(state, InviteReaderScreen(code: state.pathParameters['code'] ?? '')),
    ),
    GoRoute(
      path: '/imprimer/:familyId',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => PrintBookScreen(familyId: _id(state, 'familyId')),
    ),
    GoRoute(
      path: '/livre/:familyId',
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) => pageTurnPage(state, FamilyReaderScreen(familyId: _id(state, 'familyId'))),
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) => ShellScreen(navigationShell: navigationShell, location: state.uri.toString()),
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
      pageBuilder: (context, state) => pageTurnPage(
        state,
        WriteScreen(questionId: _id(state, 'questionId')),
        // Depuis le bilan, l'écriture (et son bilan) s'enroule vers le haut comme un parchemin.
        reverseMs: 480,
        reverseOverride: (animation, child) => WriteScreen.rollOut
            ? ScrollRoll(progress: Curves.easeInOut.transform(animation.value), child: child)
            : PageTurnSound(animation: animation, child: PageTurnTransition(animation: animation, child: child)),
      ),
    ),
  ],
);
