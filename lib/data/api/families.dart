part of '../rmth_api.dart';

/// Familles, codes et invitations.
mixin _FamilyApi on _ApiCore {
  // ---------------------------------------------------------------------------
  // Familles
  // ---------------------------------------------------------------------------

  Future<List<Family>> getFamilies() => _read(
        'families_$myId',
        () => _db
            .from('families')
            .select('id, name, owner_id, created_at, family_members(joined_at, role, profiles(*))')
            .order('created_at'),
        (json) => asJsonList(json).map(Family.fromJson).toList(),
      );

  Future<String?> createFamily(String name) async {
    await _guard(() => _db.rpc('create_family', params: {'p_name': name.trim()}));
    return null;
  }

  Future<String?> inviteToFamily(int familyId, String readerCode) async {
    final result = await _guard(
        () => _db.rpc('invite_to_family', params: {'p_family_id': familyId, 'p_reader_code': readerCode}));
    switch (result?.toString()) {
      case 'inconnu':
        throw ApiException.rejected(userMessage: 'Aucun lecteur avec ce code.');
      case 'deja':
        throw ApiException.rejected(userMessage: 'Ce lecteur fait déjà partie de la famille.');
      case 'banni':
        throw ApiException.rejected(userMessage: 'Ce lecteur est banni de cette famille : lève d\'abord le bannissement.');
    }
    return null;
  }

  Future<String?> leaveFamily(int familyId) async {
    await _guard(() => _db.rpc('leave_family', params: {'p_family_id': familyId}));
    return null;
  }

  Future<String?> removeMember(int familyId, UserId memberId) async {
    await _guard(() => _db.rpc('remove_member', params: {'p_family_id': familyId, 'p_user_id': memberId}));
    return null;
  }

  /// Bannir par e-mail ou code lecteur (ou un membre, par son compte).
  Future<String?> banFromFamily(int familyId, {String? target, UserId? memberId}) async {
    final result = await _guard(() => memberId != null
        ? _db.rpc('ban_member', params: {'p_family_id': familyId, 'p_user_id': memberId})
        : _db.rpc('ban_from_family', params: {'p_family_id': familyId, 'p_target': target ?? ''}));
    switch (result?.toString()) {
      case 'inconnu':
        throw ApiException.rejected(
            userMessage: target != null && target.contains('@') ? 'Cette adresse e-mail n\'est pas valide.' : 'Aucun lecteur avec ce code.');
      case 'soi':
        throw ApiException.rejected(userMessage: 'Tu ne peux pas te bannir toi-même.');
      case 'createur':
        throw ApiException.rejected(userMessage: 'On ne peut pas bannir le créateur de la famille.');
      case 'deja':
        throw ApiException.rejected(userMessage: 'Cette personne est déjà bannie.');
    }
    return null;
  }

  Future<List<FamilyBan>> getFamilyBans(int familyId) async {
    final json = await _guard(() => _db.rpc('family_bans_list', params: {'p_family_id': familyId}));
    return asJsonList(json).map(FamilyBan.fromJson).toList();
  }

  Future<void> unban(int banId) => _guard(() => _db.rpc('unban', params: {'p_ban_id': banId}));

  Future<void> setMemberRole(int familyId, UserId memberId, String role) => _guard(
      () => _db.rpc('set_member_role', params: {'p_family_id': familyId, 'p_user_id': memberId, 'p_role': role}));

  // ---------------------------------------------------------------------------
  // Invitations
  // ---------------------------------------------------------------------------

  Future<List<Invitation>> getIncomingInvitations() {
    final id = myId;
    return _read(
      'invitations_$id',
      () => _db
          .from('invitations')
          .select('id, family_id, inviter_id, created_at, families(name), inviter:profiles!inviter_id(*)')
          .eq('invitee_id', id)
          .order('created_at'),
      (json) => asJsonList(json).map(Invitation.fromJson).toList(),
    );
  }

  Future<String?> acceptInvitation(int invitationId) async {
    await _guard(() => _db.rpc('accept_invitation', params: {'p_invitation_id': invitationId}));
    return null;
  }

  Future<String?> declineInvitation(int invitationId) async {
    await _guard(() => _db.rpc('decline_invitation', params: {'p_invitation_id': invitationId}));
    return null;
  }
}
