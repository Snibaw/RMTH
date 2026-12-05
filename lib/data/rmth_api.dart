import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/api/api_client.dart';
import '../core/api/api_exception.dart';
import 'models/json.dart';
import 'models/models.dart';

/// Endpoints de l'API RMTH. Les méthodes d'action renvoient le `user_message` du serveur.
///
/// Les lectures gardent leur dernière réponse sur le téléphone : sans réseau, on relit cette copie
/// (lecture hors ligne) et seules l'écriture et les invitations demandent une connexion.
class RmthApi {
  RmthApi(this._client, {SharedPreferences? cache, this.onOffline, this.onOnline}) : _cache = cache;

  final ApiClient _client;
  final SharedPreferences? _cache;
  final void Function()? onOffline;
  final void Function()? onOnline;

  Future<Json> _read(String key, Future<ApiResponse> Function(bool silent) call) async {
    final cache = _cache;
    final cached = cache?.getString('cache_$key');
    try {
      final response = await call(cached != null);
      await cache?.setString('cache_$key', jsonEncode(response.json));
      onOnline?.call();
      return response.json;
    } on ApiException catch (e) {
      if (!e.isNetwork || cached == null) rethrow;
      onOffline?.call();
      return Map<String, dynamic>.from(jsonDecode(cached) as Map);
    }
  }

  /// Vide les copies locales (réglage « Vider le cache »).
  Future<void> clearCache() async {
    final cache = _cache;
    if (cache == null) return;
    for (final key in cache.getKeys().where((k) => k.startsWith('cache_')).toList()) {
      await cache.remove(key);
    }
  }

  // Catalogue
  Future<List<Category>> getCategories() async {
    final json = await _read('categories', (silent) => _client.get('categories', silent: silent));
    return asJsonList(json['data']).map(Category.fromJson).toList();
  }

  Future<List<Question>> getQuestions() async {
    final json = await _read('questions', (silent) => _client.get('questions', silent: silent));
    return asJsonList(json['data']).map(Question.fromJson).toList();
  }

  // Réponses
  Future<List<Answer>> getAnswers(int userId) async {
    final json = await _read('answers_$userId', (silent) => _client.get('answers', body: {'userId': userId}, silent: silent));
    return asJsonList(json['data']).map(Answer.fromJson).toList();
  }

  Future<String?> postAnswer(int userId, int questionId, String text) async {
    final response = await _client.post('answers', body: {
      'questionId': questionId,
      'allText': text,
      'userId': userId,
    });
    return response.userMessage;
  }

  Future<String?> deleteAnswer(int userId, int answerId) async {
    final response = await _client.delete('answers/$answerId', body: {'userId': userId});
    return response.userMessage;
  }

  // Utilisateur
  Future<Person> createUser() async {
    final response = await _client.post('user/new');
    return Person.fromJson(response.json);
  }

  Future<Person> getUser(int userId) async {
    final json = await _read('user_$userId', (silent) => _client.post('user/info', body: {'userId': userId}, silent: silent));
    return Person.fromJson(json);
  }

  /// Vérifie un numéro de lecteur auprès du serveur, sans copie locale (« Retrouver mon livre »).
  Future<Person> lookupUser(int userId) async {
    final response = await _client.post('user/info', body: {'userId': userId});
    return Person.fromJson(response.json);
  }

  Future<String?> updateUser(int userId, String firstname, String lastname) async {
    final response = await _client.post('user/update', body: {
      'userId': userId,
      'firstname': firstname,
      'lastname': lastname,
    });
    return response.userMessage;
  }

  // Familles (« circles » côté API)
  Future<List<Family>> getFamilies(int userId) async {
    final json = await _read('circles_$userId', (silent) => _client.post('circles/list', body: {'userId': userId}, silent: silent));
    return asJsonList(json['data']).map(Family.fromJson).toList();
  }

  Future<String?> createFamily(int userId, String name) async {
    final response = await _client.post('circles', body: {'name': name, 'userId': userId});
    return response.userMessage;
  }

  Future<String?> inviteToFamily(int userId, int familyId, int targetUserId) async {
    final response = await _client.post('circles/$familyId/members', body: {
      'userId': userId,
      'targetUserId': targetUserId,
    });
    return response.userMessage;
  }

  Future<String?> leaveFamily(int userId, int familyId) async {
    final response = await _client.post('circles/$familyId/leave', body: {'userId': userId});
    return response.userMessage;
  }

  Future<String?> removeMember(int userId, int familyId, int memberId) async {
    final response = await _client.delete('circles/$familyId/members/$memberId', body: {'userId': userId});
    return response.userMessage;
  }

  // Invitations
  Future<List<Invitation>> getIncomingInvitations(int userId) async {
    final json = await _read(
      'invitations_$userId',
      (silent) => _client.post('circles/invitations', body: {'userId': userId}, silent: silent),
    );
    return asJsonList(json['incoming']).map(Invitation.fromJson).toList();
  }

  Future<String?> acceptInvitation(int userId, int invitationId) async {
    final response = await _client.post('circles/invitations/$invitationId/accept', body: {'userId': userId});
    return response.userMessage;
  }

  Future<String?> declineInvitation(int userId, int invitationId) async {
    final response = await _client.post('circles/invitations/$invitationId/decline', body: {'userId': userId});
    return response.userMessage;
  }
}
