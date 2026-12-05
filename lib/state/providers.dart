import 'package:flutter_riverpod/flutter_riverpod.dart' hide Family;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api/api_client.dart';
import '../core/api/api_exception.dart';
import '../data/library.dart';
import '../data/models/models.dart';
import '../data/rmth_api.dart';

/// Surchargé dans main.dart une fois SharedPreferences chargé.
final sharedPrefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError());

/// Incrémenté à chaque échec réseau : l'appli écoute ce compteur pour afficher la popup hors ligne.
class NetworkErrorNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void report() => state++;
}

final networkErrorProvider = NotifierProvider<NetworkErrorNotifier, int>(NetworkErrorNotifier.new);

/// Vrai quand les données affichées viennent de la copie locale (pas de réseau).
class OfflineNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) {
    if (state != value) state = value;
  }
}

final offlineProvider = NotifierProvider<OfflineNotifier, bool>(OfflineNotifier.new);

final apiProvider = Provider<RmthApi>((ref) {
  final client = ApiClient(onNetworkError: () => ref.read(networkErrorProvider.notifier).report());
  return RmthApi(
    client,
    cache: ref.watch(sharedPrefsProvider),
    onOffline: () => Future.microtask(() => ref.read(offlineProvider.notifier).set(true)),
    onOnline: () => Future.microtask(() => ref.read(offlineProvider.notifier).set(false)),
  );
});

// ---------------------------------------------------------------------------
// Session : pas encore d'authentification, l'identifiant est gardé sur le téléphone.
// ---------------------------------------------------------------------------

/// `flutter run --dart-define=RMTH_USER_ID=12` pour se connecter en tant qu'un autre lecteur.
const _forcedUserId = int.fromEnvironment('RMTH_USER_ID', defaultValue: -1);

class SessionNotifier extends AsyncNotifier<Person> {
  static const _userIdKey = 'userId';

  @override
  Future<Person> build() async {
    final api = ref.watch(apiProvider);
    if (_forcedUserId >= 0) return api.getUser(_forcedUserId);

    final prefs = ref.watch(sharedPrefsProvider);
    final storedId = prefs.getInt(_userIdKey);
    if (storedId != null) {
      try {
        return await api.getUser(storedId);
      } on ApiException catch (e) {
        // Lecteur inconnu du serveur : on en crée un nouveau. Les autres erreurs remontent.
        if (e.kind != ApiErrorKind.rejected) rethrow;
      }
    }
    final user = await api.createUser();
    await prefs.setInt(_userIdKey, user.id);
    return user;
  }

  /// Reprend un livre existant à partir de son numéro de lecteur (nouveau téléphone).
  /// Lève une [ApiException] si le numéro est inconnu.
  Future<Person> adopt(int userId) async {
    final person = await ref.read(apiProvider).lookupUser(userId);
    await ref.read(sharedPrefsProvider).setInt(_userIdKey, person.id);
    ref.invalidateSelf();
    return person;
  }

  Future<String?> rename(String firstname, String lastname) async {
    final current = await future;
    final api = ref.read(apiProvider);
    final message = await api.updateUser(current.id, firstname, lastname);
    state = AsyncData(await api.getUser(current.id));
    return message;
  }
}

final sessionProvider = AsyncNotifierProvider<SessionNotifier, Person>(SessionNotifier.new);

final _userIdProvider = FutureProvider<int>((ref) => ref.watch(sessionProvider.selectAsync((u) => u.id)));

// ---------------------------------------------------------------------------
// Données
// ---------------------------------------------------------------------------

class Catalog {
  const Catalog(this.categories, this.questions);

  final List<Category> categories;
  final List<Question> questions;
}

final catalogProvider = FutureProvider<Catalog>((ref) async {
  final api = ref.watch(apiProvider);
  final results = await Future.wait<Object>([api.getCategories(), api.getQuestions()]);
  return Catalog(results[0] as List<Category>, results[1] as List<Question>);
});

final answersProvider = FutureProvider<List<Answer>>((ref) async {
  final userId = await ref.watch(_userIdProvider.future);
  return ref.watch(apiProvider).getAnswers(userId);
});

final familiesProvider = FutureProvider<List<Family>>((ref) async {
  final userId = await ref.watch(_userIdProvider.future);
  return ref.watch(apiProvider).getFamilies(userId);
});

final invitationsProvider = FutureProvider<List<Invitation>>((ref) async {
  final userId = await ref.watch(_userIdProvider.future);
  return ref.watch(apiProvider).getIncomingInvitations(userId);
});

final libraryProvider = FutureProvider<Library>((ref) async {
  final results = await Future.wait<Object>([
    ref.watch(catalogProvider.future),
    ref.watch(answersProvider.future),
    ref.watch(familiesProvider.future),
    ref.watch(sessionProvider.future),
  ]);
  final catalog = results[0] as Catalog;
  return Library(
    categories: catalog.categories,
    questions: catalog.questions,
    answers: results[1] as List<Answer>,
    families: results[2] as List<Family>,
    me: results[3] as Person,
  );
});

/// Rafraîchit les données qui bougent (tirer pour rafraîchir).
Future<void> refreshBook(WidgetRef ref) async {
  ref.invalidate(answersProvider);
  ref.invalidate(familiesProvider);
  ref.invalidate(invitationsProvider);
  try {
    await ref.read(libraryProvider.future);
  } catch (_) {
    // L'erreur est déjà affichée par l'écran ou la popup hors ligne.
  }
}

/// Recharge tout, session comprise (bouton « Réessayer »).
void retryEverything(WidgetRef ref) {
  ref.invalidate(sessionProvider);
  ref.invalidate(catalogProvider);
  ref.invalidate(answersProvider);
  ref.invalidate(familiesProvider);
  ref.invalidate(invitationsProvider);
}

// ---------------------------------------------------------------------------
// Actions
// ---------------------------------------------------------------------------

final bookActionsProvider = Provider<BookActions>(BookActions.new);

class BookActions {
  BookActions(this._ref);

  final Ref _ref;

  RmthApi get _api => _ref.read(apiProvider);

  Future<int> _me() async => (await _ref.read(sessionProvider.future)).id;

  Future<void> _reload(List<ProviderOrFamily> providers) async {
    for (final p in providers) {
      _ref.invalidate(p);
    }
    try {
      await _ref.read(libraryProvider.future);
    } catch (_) {}
  }

  Future<String?> saveAnswer(int questionId, String text) async {
    final message = await _api.postAnswer(await _me(), questionId, text);
    await _reload([answersProvider]);
    return message;
  }

  /// Efface toutes les pages du lecteur, une par une (l'API n'a pas de suppression groupée).
  Future<int> deleteAllMyAnswers() async {
    final me = await _me();
    final answers = await _ref.read(answersProvider.future);
    var count = 0;
    for (final answer in answers.where((a) => a.userId == me)) {
      await _api.deleteAnswer(me, answer.id);
      count++;
    }
    await _reload([answersProvider]);
    return count;
  }

  Future<String?> deleteAnswer(int answerId) async {
    final message = await _api.deleteAnswer(await _me(), answerId);
    await _reload([answersProvider]);
    return message;
  }

  Future<String?> rename(String firstname, String lastname) =>
      _ref.read(sessionProvider.notifier).rename(firstname, lastname);

  Future<String?> createFamily(String name) async {
    final message = await _api.createFamily(await _me(), name);
    await _reload([familiesProvider]);
    return message;
  }

  Future<String?> inviteToFamily(int familyId, int targetUserId) async {
    final message = await _api.inviteToFamily(await _me(), familyId, targetUserId);
    await _reload([familiesProvider]);
    return message;
  }

  Future<String?> leaveFamily(int familyId) async {
    final message = await _api.leaveFamily(await _me(), familyId);
    await _reload([familiesProvider, answersProvider]);
    return message;
  }

  Future<String?> removeMember(int familyId, int memberId) async {
    final message = await _api.removeMember(await _me(), familyId, memberId);
    await _reload([familiesProvider, answersProvider]);
    return message;
  }

  Future<String?> acceptInvitation(int invitationId) async {
    final message = await _api.acceptInvitation(await _me(), invitationId);
    await _reload([invitationsProvider, familiesProvider, answersProvider]);
    return message;
  }

  Future<String?> declineInvitation(int invitationId) async {
    final message = await _api.declineInvitation(await _me(), invitationId);
    await _reload([invitationsProvider]);
    return message;
  }
}
