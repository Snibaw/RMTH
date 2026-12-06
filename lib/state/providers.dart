import 'package:flutter_riverpod/flutter_riverpod.dart' hide Family;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Session;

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
  return RmthApi(
    Supabase.instance.client,
    cache: ref.watch(sharedPrefsProvider),
    onNetworkError: () => ref.read(networkErrorProvider.notifier).report(),
    onOffline: () => Future.microtask(() => ref.read(offlineProvider.notifier).set(true)),
    onOnline: () => Future.microtask(() => ref.read(offlineProvider.notifier).set(false)),
  );
});

// ---------------------------------------------------------------------------
// Session : compte Supabase anonyme au premier lancement, adresse e-mail facultative
// pour retrouver son livre sur un autre téléphone.
// ---------------------------------------------------------------------------

class SessionNotifier extends AsyncNotifier<Person> {
  @override
  Future<Person> build() async {
    final api = ref.watch(apiProvider);
    await api.ensureSignedIn();
    return api.getMe();
  }

  Future<String?> rename(String firstname, String lastname) async {
    final api = ref.read(apiProvider);
    final message = await api.updateMe(firstname, lastname);
    state = AsyncData(await api.getMe());
    return message;
  }

  /// « Sauvegarder mon livre » : relie [email] au livre une fois le code reçu confirmé.
  Future<String> confirmLink(String email, String code) async {
    final api = ref.read(apiProvider);
    final message = await api.confirmLinkCode(email, code);
    state = AsyncData(await api.getMe());
    return message;
  }

  /// « Retrouver mon livre » : ce téléphone passe sur le livre relié à [email].
  Future<Person> recover(String email, String code) async {
    await ref.read(apiProvider).confirmRecoveryCode(email, code);
    ref.invalidateSelf();
    return future;
  }
}

final sessionProvider = AsyncNotifierProvider<SessionNotifier, Person>(SessionNotifier.new);

/// Attend que la session soit ouverte, et recharge les données quand le lecteur change.
final _userIdProvider = FutureProvider<UserId>((ref) => ref.watch(sessionProvider.selectAsync((u) => u.id)));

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
  await ref.watch(_userIdProvider.future);
  return ref.watch(apiProvider).getAnswers();
});

final familiesProvider = FutureProvider<List<Family>>((ref) async {
  await ref.watch(_userIdProvider.future);
  return ref.watch(apiProvider).getFamilies();
});

final invitationsProvider = FutureProvider<List<Invitation>>((ref) async {
  await ref.watch(_userIdProvider.future);
  return ref.watch(apiProvider).getIncomingInvitations();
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

  Future<void> _reload(List<ProviderOrFamily> providers) async {
    for (final p in providers) {
      _ref.invalidate(p);
    }
    try {
      await _ref.read(libraryProvider.future);
    } catch (_) {}
  }

  Future<String?> saveAnswer(int questionId, String text) async {
    final message = await _api.saveAnswer(questionId, text);
    await _reload([answersProvider]);
    return message;
  }

  /// Efface toutes les pages du lecteur.
  Future<int> deleteAllMyAnswers() async {
    final count = await _api.deleteAllMyAnswers();
    await _reload([answersProvider]);
    return count;
  }

  Future<String?> deleteAnswer(int answerId) async {
    final message = await _api.deleteAnswer(answerId);
    await _reload([answersProvider]);
    return message;
  }

  Future<String?> rename(String firstname, String lastname) =>
      _ref.read(sessionProvider.notifier).rename(firstname, lastname);

  Future<String?> createFamily(String name) async {
    final message = await _api.createFamily(name);
    await _reload([familiesProvider]);
    return message;
  }

  Future<String?> inviteToFamily(int familyId, String readerCode) async {
    final message = await _api.inviteToFamily(familyId, readerCode);
    await _reload([familiesProvider]);
    return message;
  }

  Future<String?> leaveFamily(int familyId) async {
    final message = await _api.leaveFamily(familyId);
    await _reload([familiesProvider, answersProvider]);
    return message;
  }

  Future<String?> removeMember(int familyId, UserId memberId) async {
    final message = await _api.removeMember(familyId, memberId);
    await _reload([familiesProvider, answersProvider]);
    return message;
  }

  Future<String?> acceptInvitation(int invitationId) async {
    final message = await _api.acceptInvitation(invitationId);
    await _reload([invitationsProvider, familiesProvider, answersProvider]);
    return message;
  }

  Future<String?> declineInvitation(int invitationId) async {
    final message = await _api.declineInvitation(invitationId);
    await _reload([invitationsProvider]);
    return message;
  }
}
