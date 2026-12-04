import '../core/api/api_client.dart';
import 'models/json.dart';
import 'models/models.dart';

/// Endpoints de l'API RMTH. Les méthodes d'action renvoient le `user_message` du serveur.
class RmthApi {
  RmthApi(this._client);

  final ApiClient _client;

  // Catalogue
  Future<List<Category>> getCategories() async {
    final response = await _client.get('categories');
    return asJsonList(response.json['data']).map(Category.fromJson).toList();
  }

  Future<List<Question>> getQuestions() async {
    final response = await _client.get('questions');
    return asJsonList(response.json['data']).map(Question.fromJson).toList();
  }

  // Réponses
  Future<List<Answer>> getAnswers(int userId) async {
    final response = await _client.get('answers', body: {'userId': userId});
    return asJsonList(response.json['data']).map(Answer.fromJson).toList();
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
    final response = await _client.post('circles/list', body: {'userId': userId});
    return asJsonList(response.json['data']).map(Family.fromJson).toList();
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
    final response = await _client.post('circles/invitations', body: {'userId': userId});
    return asJsonList(response.json['incoming']).map(Invitation.fromJson).toList();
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
