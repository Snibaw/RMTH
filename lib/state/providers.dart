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
// Session : compte Supabase anonyme au premier lancement, compte Google facultatif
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

  /// « Sauvegarder mon livre » : relie un compte Google au livre. Faux si ce compte a déjà un livre.
  Future<bool> linkGoogle() async {
    final api = ref.read(apiProvider);
    final config = await ref.read(configProvider.future);
    final linked = await api.linkGoogle(config.googleWebClientId);
    if (linked) state = AsyncData(await api.getMe());
    return linked;
  }

  /// « Retrouver mon livre » : ce téléphone passe sur le livre relié au compte Google.
  Future<Person> signInWithGoogle() async {
    final config = await ref.read(configProvider.future);
    await ref.read(apiProvider).signInWithGoogle(config.googleWebClientId);
    ref.invalidateSelf();
    return future;
  }

  /// Supprime le compte, puis ouvre un livre neuf.
  Future<void> deleteAccount() async {
    await ref.read(apiProvider).deleteMyAccount();
    ref.invalidateSelf();
  }
}

final sessionProvider = AsyncNotifierProvider<SessionNotifier, Person>(SessionNotifier.new);

/// Attend que la session soit ouverte, et recharge les données quand le lecteur change.
final _userIdProvider = FutureProvider<UserId>((ref) => ref.watch(sessionProvider.selectAsync((u) => u.id)));

// ---------------------------------------------------------------------------
// Données
// ---------------------------------------------------------------------------

/// Configuration à distance (message, version minimale, options), lue au démarrage.
final configProvider = FutureProvider<AppConfig>((ref) async {
  try {
    return await ref.watch(apiProvider).getConfig();
  } catch (_) {
    return const AppConfig();
  }
});

class Catalog {
  const Catalog(this.categories, this.questions, this.packs);

  final List<Category> categories;
  final List<Question> questions;
  final List<Pack> packs;
}

final catalogProvider = FutureProvider<Catalog>((ref) async {
  final api = ref.watch(apiProvider);
  final version = (await ref.watch(configProvider.future)).catalogVersion;
  final results = await Future.wait<Object>([
    api.getCategories(version: version),
    api.getQuestions(version: version),
    api.getPacks(version: version).catchError((_) => <Pack>[]),
  ]);
  return Catalog(results[0] as List<Category>, results[1] as List<Question>, results[2] as List<Pack>);
});

final answersProvider = FutureProvider<List<Answer>>((ref) async {
  await ref.watch(_userIdProvider.future);
  return ref.watch(apiProvider).getAnswers();
});

final customQuestionsProvider = FutureProvider<List<Question>>((ref) async {
  await ref.watch(_userIdProvider.future);
  return ref.watch(apiProvider).getCustomQuestions();
});

final myPacksProvider = FutureProvider<Set<int>>((ref) async {
  await ref.watch(_userIdProvider.future);
  try {
    return await ref.watch(apiProvider).getMyPacks();
  } catch (_) {
    return <int>{};
  }
});

/// Réactions, petits mots, fichiers et parentés : chargés à part, sans bloquer l'affichage du livre.
class Social {
  const Social({this.reactions = const [], this.comments = const [], this.media = const [], this.relations = const []});

  final List<Reaction> reactions;
  final List<PageComment> comments;
  final List<MediaItem> media;
  final List<Relation> relations;

  List<Reaction> reactionsOn(int answerId) => reactions.where((r) => r.answerId == answerId).toList();
  List<PageComment> commentsOn(int answerId) => comments.where((c) => c.answerId == answerId).toList();
  List<MediaItem> mediaOf(int answerId) =>
      media.where((m) => m.answerId == answerId).toList()..sort((a, b) => a.position.compareTo(b.position));

  String? relationOf(UserId me, UserId other) {
    for (final r in relations) {
      if (r.userId == me && r.relatedId == other) return r.relation;
    }
    return null;
  }
}

final socialProvider = FutureProvider<Social>((ref) async {
  await ref.watch(_userIdProvider.future);
  final api = ref.watch(apiProvider);
  Future<List<T>> safe<T>(Future<List<T>> f) => f.catchError((_) => <T>[]);
  final results = await Future.wait<Object>([
    safe(api.getReactions()),
    safe(api.getComments()),
    safe(api.getMedia()),
    safe(api.getRelations()),
  ]);
  return Social(
    reactions: results[0] as List<Reaction>,
    comments: results[1] as List<PageComment>,
    media: results[2] as List<MediaItem>,
    relations: results[3] as List<Relation>,
  );
});

final activityProvider = FutureProvider<List<ActivityEvent>>((ref) async {
  await ref.watch(_userIdProvider.future);
  return ref.watch(apiProvider).getActivity();
});

final capsulesProvider = FutureProvider<List<Capsule>>((ref) async {
  await ref.watch(_userIdProvider.future);
  try {
    return await ref.watch(apiProvider).getCapsules();
  } catch (_) {
    return const <Capsule>[];
  }
});

final serverDraftsProvider = FutureProvider<Map<int, ServerDraft>>((ref) async {
  await ref.watch(_userIdProvider.future);
  try {
    final drafts = await ref.watch(apiProvider).getDrafts();
    return {for (final d in drafts) d.questionId: d};
  } catch (_) {
    return const <int, ServerDraft>{};
  }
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
    ref.watch(customQuestionsProvider.future).catchError((_) => <Question>[]),
    ref.watch(myPacksProvider.future),
  ]);
  final catalog = results[0] as Catalog;
  return Library(
    categories: catalog.categories,
    questions: catalog.questions,
    answers: results[1] as List<Answer>,
    families: results[2] as List<Family>,
    me: results[3] as Person,
    customQuestions: results[4] as List<Question>,
    packs: catalog.packs,
    enabledPacks: results[5] as Set<int>,
  );
});

/// Le livre d'un proche sans compte (B8), vu par un membre de sa famille qui l'écrit.
final managedLibraryProvider = FutureProvider.family<Library, UserId>((ref, userId) async {
  final library = await ref.watch(libraryProvider.future);
  return library.asSeenBy(library.person(userId));
});

/// Rafraîchit les données qui bougent (tirer pour rafraîchir).
Future<void> refreshBook(WidgetRef ref) async {
  ref.invalidate(answersProvider);
  ref.invalidate(familiesProvider);
  ref.invalidate(invitationsProvider);
  ref.invalidate(customQuestionsProvider);
  ref.invalidate(socialProvider);
  ref.invalidate(activityProvider);
  ref.invalidate(capsulesProvider);
  try {
    await ref.read(libraryProvider.future);
  } catch (_) {
    // L'erreur est déjà affichée par l'écran ou la popup hors ligne.
  }
}

/// Recharge tout, session comprise (bouton « Réessayer »).
void retryEverything(WidgetRef ref) {
  ref.invalidate(configProvider);
  ref.invalidate(sessionProvider);
  ref.invalidate(catalogProvider);
  ref.invalidate(customQuestionsProvider);
  ref.invalidate(myPacksProvider);
  ref.invalidate(socialProvider);
  ref.invalidate(activityProvider);
  ref.invalidate(capsulesProvider);
  ref.invalidate(serverDraftsProvider);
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

  /// Enregistre la page et renvoie son id (pour y attacher photos et enregistrements).
  Future<int> saveAnswer(int questionId, String text, {PageDetails details = const PageDetails(), UserId? forUser}) async {
    final id = await _api.saveAnswer(questionId, text, details: details, forUser: forUser);
    await _reload([answersProvider, serverDraftsProvider]);
    return id;
  }

  Future<void> restoreAnswer(int answerId) async {
    await _api.restoreAnswer(answerId);
    await _reload([answersProvider]);
  }

  Future<void> purgeAnswer(int answerId) async {
    await _api.purgeAnswer(answerId);
    await _reload([answersProvider]);
  }

  Future<void> restoreVersion(int answerId, String text) async {
    await _api.restoreVersion(answerId, text);
    await _reload([answersProvider]);
  }

  Future<void> askQuestion(UserId targetId, String text) async {
    await _api.askQuestion(targetId, text);
    await _reload([customQuestionsProvider]);
  }

  Future<void> deleteCustomQuestion(int customId) async {
    await _api.deleteCustomQuestion(customId);
    await _reload([customQuestionsProvider, answersProvider]);
  }

  Future<void> react(int answerId, ReactionKind? kind) async {
    await _api.react(answerId, kind);
    _ref.invalidate(socialProvider);
  }

  Future<void> addComment(int answerId, String text, {bool isVersion = false}) async {
    await _api.addComment(answerId, text, isVersion: isVersion);
    _ref.invalidate(socialProvider);
  }

  Future<void> deleteComment(int commentId) async {
    await _api.deleteComment(commentId);
    _ref.invalidate(socialProvider);
  }

  Future<void> deleteMedia(MediaItem item) async {
    await _api.deleteMedia(item);
    _ref.invalidate(socialProvider);
  }

  Future<void> setRelation(UserId relatedId, String relation) async {
    await _api.setRelation(relatedId, relation);
    _ref.invalidate(socialProvider);
  }

  Future<void> setPack(int packId, bool enabled) async {
    await _api.setPack(packId, enabled);
    await _reload([myPacksProvider]);
  }

  Future<void> updateProfile(Map<String, Object?> fields, {UserId? forUser}) async {
    await _api.updateProfile(fields, forUser: forUser);
    _ref.invalidate(sessionProvider);
    await _reload([familiesProvider]);
  }

  Future<void> setGuardian(UserId? guardianId) async {
    await _api.setGuardian(guardianId);
    _ref.invalidate(sessionProvider);
  }

  Future<void> setMemberRole(int familyId, UserId memberId, String role) async {
    await _api.setMemberRole(familyId, memberId, role);
    await _reload([familiesProvider]);
  }

  Future<int> joinWithCode(String code) async {
    final id = await _api.joinWithCode(code);
    await _reload([familiesProvider, answersProvider, invitationsProvider, customQuestionsProvider]);
    return id;
  }

  Future<UserId> createManagedBook(int familyId, String firstname, String lastname) async {
    final id = await _api.createManagedBook(familyId, firstname, lastname);
    await _reload([familiesProvider]);
    return id;
  }

  Future<void> deleteManagedBook(UserId userId) async {
    await _api.deleteManagedBook(userId);
    await _reload([familiesProvider, answersProvider]);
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
    return message ?? 'Page mise à la corbeille : tu peux la récupérer pendant 30 jours.';
  }

  Future<String?> rename(String firstname, String lastname, {UserId? forUser}) async {
    if (forUser == null) return _ref.read(sessionProvider.notifier).rename(firstname, lastname);
    final message = await _api.updateMe(firstname, lastname, forUser: forUser);
    await _reload([familiesProvider]);
    return message;
  }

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
