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

  Future<void> setMemberRole(int familyId, UserId memberId, String role) => _guard(
      () => _db.rpc('set_member_role', params: {'p_family_id': familyId, 'p_user_id': memberId, 'p_role': role}));

  /// Code à partager pour rejoindre la famille (valable 30 jours).
  Future<String> familyCode(int familyId) async {
    final code = await _guard(() => _db.rpc('family_code', params: {'p_family_id': familyId}));
    return code.toString();
  }

  /// Aperçu d'une famille avant de la rejoindre : son nom, les prénoms des membres et le nombre de
  /// mes pages « toutes mes familles » qu'elle pourra lire. Null si le code n'est pas valable.
  Future<FamilyPreview?> familyPreview(String code) async {
    final res = await _guard(() => _db.rpc('family_preview', params: {'p_code': code}));
    if (res is! Map) return null;
    return FamilyPreview(
      name: asString(res['name']),
      members: [for (final m in (res['members'] as List? ?? const [])) if (m != null) m.toString()],
      alreadyMember: res['already'] == true,
      sharedPages: asInt(res['shared_pages'], 0),
    );
  }

  Future<int> joinWithCode(String code) async {
    final id = asInt(await _guard(() => _db.rpc('join_family_with_code', params: {'p_code': code})), 0);
    // Un code faux renvoie 0 (le serveur compte les essais : au-delà de 10 par heure, ils sont refusés).
    if (id == -1) {
      throw ApiException.rejected(
          userMessage: 'Tu as été retiré de cette famille : demande à l\'un de ses membres de t\'inviter.');
    }
    if (id <= 0) throw ApiException.rejected(userMessage: 'Ce code de famille n\'existe pas ou n\'est plus valable.');
    return id;
  }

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
