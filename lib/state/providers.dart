import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart' hide Family;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Session;

import '../core/api/api_exception.dart';
import '../data/library.dart';
import '../data/models/models.dart';
import '../data/rmth_api.dart';
import 'outbox.dart';
import '../core/i18n/i18n.dart';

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
// Session : Google (option principale), e-mail + mot de passe, ou mode démo (sans compte).
// Un compte déjà connu retrouve son livre, sinon un livre neuf est ouvert.
// ---------------------------------------------------------------------------

class SessionNotifier extends AsyncNotifier<Person> {
  @override
  Future<Person> build() async {
    final api = ref.watch(apiProvider);
    if (!api.isSignedIn) throw ApiException.rejected(userMessage: tr('Connecte-toi pour ouvrir ton livre.'));
    return api.getMe();
  }

  Future<String?> rename(String firstname, String lastname) async {
    final api = ref.read(apiProvider);
    final message = await api.updateMe(firstname, lastname);
    state = AsyncData(await api.getMe());
    return message;
  }

  /// Connexion Google : ce téléphone ouvre le livre relié au compte (neuf s'il n'existe pas encore).
  /// [idToken] : jeton déjà obtenu par le bouton Google du site web.
  Future<Person> signInWithGoogle({String? idToken}) async {
    final config = await ref.read(configProvider.future);
    await ref.read(apiProvider).signInWithGoogleToken(config.googleWebClientId, idToken);
    ref.invalidateSelf();
    return future;
  }

  /// Relit le lecteur après une connexion (e-mail, démo) ou un passage démo → compte.
  Future<Person> reload() {
    ref.invalidateSelf();
    return future;
  }

  /// Déconnexion de ce téléphone, ou de tous ([everywhere]) ; le livre reste sur le serveur.
  Future<void> signOut({bool everywhere = false}) async {
    await ref.read(apiProvider).signOut(everywhere: everywhere);
    ref.invalidateSelf();
  }

  /// Supprime le compte et tout son contenu.
  Future<void> deleteAccount() async {
    await ref.read(apiProvider).deleteMyAccount();
    ref.invalidateSelf();
  }
}

final sessionProvider = AsyncNotifierProvider<SessionNotifier, Person>(SessionNotifier.new);

/// Mode démo : livre privé, texte seul, aucun échange (famille, post-it, réactions…).
final isDemoProvider = Provider<bool>((ref) => ref.watch(sessionProvider).valueOrNull?.isAnonymous ?? false);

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
  const Catalog(this.categories, this.questions);

  final List<Category> categories;
  final List<Question> questions;
}

final catalogProvider = FutureProvider<Catalog>((ref) async {
  final api = ref.watch(apiProvider);
  final version = (await ref.watch(configProvider.future)).catalogVersion;
  final results = await Future.wait<Object>([
    api.getCategories(version: version),
    api.getQuestions(version: version),
  ]);
  return Catalog(results[0] as List<Category>, results[1] as List<Question>);
});

/// La question de la semaine, commune à tous.
final weeklyQuestionProvider = FutureProvider<WeeklyQuestion?>((ref) async {
  await ref.watch(_userIdProvider.future);
  try {
    return await ref.watch(apiProvider).getWeeklyQuestion();
  } catch (_) {
    return null;
  }
});

final answersProvider = FutureProvider<List<Answer>>((ref) async {
  await ref.watch(_userIdProvider.future);
  return ref.watch(apiProvider).getAnswers();
});

final customQuestionsProvider = FutureProvider<List<Question>>((ref) async {
  await ref.watch(_userIdProvider.future);
  return ref.watch(apiProvider).getCustomQuestions();
});

/// Questions marquées « je ne suis pas concerné ».
final skippedQuestionsProvider = FutureProvider<Set<int>>((ref) async {
  await ref.watch(_userIdProvider.future);
  try {
    return await ref.watch(apiProvider).getSkippedQuestions();
  } catch (_) {
    return <int>{};
  }
});

/// Réactions, petits mots, fichiers et parentés : chargés à part, sans bloquer l'affichage du livre.
class Social {
  Social({
    this.reactions = const [],
    this.comments = const [],
    this.media = const [],
    this.relations = const [],
    this.commentReactions = const [],
  });

  final List<Reaction> reactions;
  final List<PageComment> comments;
  final List<MediaItem> media;
  final List<Relation> relations;
  final List<CommentReaction> commentReactions;

  // Index par page, calculés une seule fois (avant : un parcours de toute la liste à chaque appel).
  late final Map<int, List<Reaction>> _reactionsByPage = _group(reactions, (r) => r.answerId);
  late final Map<int, List<PageComment>> _commentsByPage = _group(comments, (c) => c.answerId);
  late final Map<int, List<CommentReaction>> _reactionsByComment = _group(commentReactions, (r) => r.commentId);
  late final Map<int, List<MediaItem>> _mediaByPage = {
    for (final e in _group(media, (m) => m.answerId).entries)
      e.key: e.value..sort((a, b) => a.position.compareTo(b.position)),
  };

  static Map<int, List<T>> _group<T>(List<T> items, int Function(T) key) {
    final map = <int, List<T>>{};
    for (final item in items) {
      (map[key(item)] ??= []).add(item);
    }
    return map;
  }

  List<Reaction> reactionsOn(int answerId) => _reactionsByPage[answerId] ?? const [];
  List<PageComment> commentsOn(int answerId) => _commentsByPage[answerId] ?? const [];
  List<CommentReaction> reactionsToComment(int commentId) => _reactionsByComment[commentId] ?? const [];
  List<MediaItem> mediaOf(int answerId) => _mediaByPage[answerId] ?? const [];

  String? relationOf(UserId me, UserId other) {
    for (final r in relations) {
      if (r.userId == me && r.relatedId == other) return r.relation;
    }
    return null;
  }
}

/// Réactions, petits mots et fichiers d'une seule page. Un widget qui regarde ce provider
/// ne se redessine que si SA page a changé, pas à chaque réaction ailleurs dans le livre.
class PageExtras {
  const PageExtras({this.reactions = const [], this.comments = const [], this.media = const []});

  final List<Reaction> reactions;
  final List<PageComment> comments;
  final List<MediaItem> media;

  @override
  bool operator ==(Object other) =>
      other is PageExtras &&
      listEquals(other.reactions, reactions) &&
      listEquals(other.comments, comments) &&
      listEquals(other.media, media);

  @override
  int get hashCode => Object.hash(Object.hashAll(reactions), Object.hashAll(comments), Object.hashAll(media));
}

final pageExtrasProvider = Provider.family<PageExtras, int>((ref, answerId) {
  return ref.watch(socialProvider.select((async) {
    final social = async.valueOrNull;
    if (social == null) return const PageExtras();
    return PageExtras(
      reactions: social.reactionsOn(answerId),
      comments: social.commentsOn(answerId),
      media: social.mediaOf(answerId),
    );
  }));
});

final socialProvider = FutureProvider<Social>((ref) async {
  await ref.watch(_userIdProvider.future);
  final api = ref.watch(apiProvider);
  Future<List<T>> safe<T>(Future<List<T>> f) => f.catchError((_) => <T>[]);
  final results = await Future.wait<Object>([
    safe(api.getReactions()),
    safe(api.getComments()),
    safe(api.getMedia()),
    safe(api.getRelations()),
    safe(api.getCommentReactions()),
  ]);
  return Social(
    reactions: results[0] as List<Reaction>,
    comments: results[1] as List<PageComment>,
    media: results[2] as List<MediaItem>,
    relations: results[3] as List<Relation>,
    commentReactions: results[4] as List<CommentReaction>,
  );
});

final activityProvider = FutureProvider<List<ActivityEvent>>((ref) async {
  await ref.watch(_userIdProvider.future);
  return ref.watch(apiProvider).getActivity();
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
    ref.watch(skippedQuestionsProvider.future),
  ]);
  final catalog = results[0] as Catalog;
  return Library(
    categories: catalog.categories,
    questions: catalog.questions,
    answers: results[1] as List<Answer>,
    families: results[2] as List<Family>,
    me: results[3] as Person,
    customQuestions: results[4] as List<Question>,
    skipped: results[5] as Set<int>,
  );
});

/// Rafraîchit les données qui bougent (tirer pour rafraîchir).
Future<void> refreshBook(WidgetRef ref) async {
  // Tirer la page, c'est aussi renvoyer les pages écrites sans réseau.
  await ref.read(outboxProvider).flush();
  ref.invalidate(answersProvider);
  ref.invalidate(familiesProvider);
  ref.invalidate(invitationsProvider);
  ref.invalidate(customQuestionsProvider);
  ref.invalidate(socialProvider);
  ref.invalidate(activityProvider);
  ref.invalidate(weeklyQuestionProvider);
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
  ref.invalidate(skippedQuestionsProvider);
  ref.invalidate(socialProvider);
  ref.invalidate(activityProvider);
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
  Future<int> saveAnswer(
    int questionId,
    String text, {
    PageDetails details = const PageDetails(),
    bool toldAloud = false,
  }) async {
    final id = await _api.saveAnswer(questionId, text, details: details, toldAloud: toldAloud);
    await _reload([answersProvider, serverDraftsProvider]);
    return id;
  }

  /// Envoie une page complète : son texte (ou sa voix), puis ses photos et son enregistrement.
  /// Une page est soit écrite, soit racontée : l'ancien enregistrement est retiré quand on
  /// réécrit la page, ou remplacé quand on en enregistre un nouveau.
  /// Les fichiers envoyés sont retirés de [PageToSend.media] au fur et à mesure (reprise sans doublon).
  Future<int> savePage(PageToSend page) async {
    final id = await _api.saveAnswer(
      page.questionId,
      page.text,
      details: page.details,
      toldAloud: page.toldAloud,
    );
    final current = await _api.getMediaOf(id);
    final newVoice = page.media.any((m) => m.kind == MediaKind.audio);
    if (!page.toldAloud || newVoice) {
      for (final old in current.where((m) => m.kind == MediaKind.audio)) {
        await _api.deleteMedia(old);
      }
    }
    var position = current.where((m) => m.kind == MediaKind.photo).length;
    while (page.media.isNotEmpty) {
      final m = page.media.first;
      final path = await _api.uploadFile(m.bytes, extension: m.extension, contentType: m.contentType);
      await _api.addMedia(
        id,
        m.kind,
        path,
        durationMs: m.durationMs,
        position: m.kind == MediaKind.photo ? position++ : 0,
        caption: m.caption,
        takenYear: m.takenYear,
        waveform: m.waveform,
      );
      page.media.removeAt(0);
    }
    _ref.invalidate(socialProvider);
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

  /// « Je ne suis pas concerné par cette question » (ou l'inverse).
  Future<void> setSkipped(int questionId, bool skipped) async {
    await _api.setSkipped(questionId, skipped);
    await _reload([skippedQuestionsProvider]);
  }

  Future<void> askQuestion(UserId targetId, String text) async {
    await _api.askQuestion(targetId, text);
    await _reload([customQuestionsProvider]);
  }

  Future<void> askFamilies(List<int> familyIds, String text) async {
    await _api.askFamilies(familyIds, text);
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

  Future<void> reactToComment(int commentId, ReactionKind? kind) async {
    await _api.reactToComment(commentId, kind);
    _ref.invalidate(socialProvider);
  }

  Future<void> addComment(int answerId, String text, {int? replyTo}) async {
    await _api.addComment(answerId, text, replyTo: replyTo);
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

  Future<void> updateMedia(MediaItem item, {required String caption, int? takenYear}) async {
    await _api.updateMedia(item.id, caption: caption, takenYear: takenYear);
    _ref.invalidate(socialProvider);
  }

  Future<void> setRelation(UserId relatedId, String relation) async {
    await _api.setRelation(relatedId, relation);
    _ref.invalidate(socialProvider);
  }

  Future<void> updateProfile(Map<String, Object?> fields) async {
    await _api.updateProfile(fields);
    _ref.invalidate(sessionProvider);
    await _reload([familiesProvider]);
  }

  Future<void> setMemberRole(int familyId, UserId memberId, String role) async {
    await _api.setMemberRole(familyId, memberId, role);
    await _reload([familiesProvider]);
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
    return message ?? tr('Page mise à la corbeille : tu peux la récupérer pendant 30 jours.');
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
