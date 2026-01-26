import 'package:supabase_flutter/supabase_flutter.dart';

/// Workspace model representing a collaborative space for users
class Workspace {
  final String id;
  final String name;
  final String? description;
  final String ownerId;
  final String? imageUrl;
  final DateTime createdAt;
  final DateTime updatedAt;

  Workspace({
    required this.id,
    required this.name,
    this.description,
    required this.ownerId,
    this.imageUrl,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Workspace.fromMap(Map<String, dynamic> map) {
    return Workspace(
      id: map['id'] as String,
      name: map['name'] as String,
      description: map['description'] as String?,
      ownerId: map['owner_id'] as String,
      imageUrl: map['image_url'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'owner_id': ownerId,
      'image_url': imageUrl,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  Workspace copyWith({
    String? id,
    String? name,
    String? description,
    String? ownerId,
    String? imageUrl,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Workspace(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      ownerId: ownerId ?? this.ownerId,
      imageUrl: imageUrl ?? this.imageUrl,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// Workspace member model
class WorkspaceMember {
  final String id;
  final String workspaceId;
  final String userId;
  final String role; // 'owner', 'admin', 'member'
  final DateTime joinedAt;
  final String? userEmail;
  final String? userName;
  final String? userAvatar;

  WorkspaceMember({
    required this.id,
    required this.workspaceId,
    required this.userId,
    required this.role,
    required this.joinedAt,
    this.userEmail,
    this.userName,
    this.userAvatar,
  });

  factory WorkspaceMember.fromMap(Map<String, dynamic> map) {
    // Handle nested user profile data if present
    final profile = map['profiles'] as Map<String, dynamic>?;
    
    return WorkspaceMember(
      id: map['id'] as String,
      workspaceId: map['workspace_id'] as String,
      userId: map['user_id'] as String,
      role: map['role'] as String,
      joinedAt: DateTime.parse(map['joined_at'] as String),
      userEmail: profile?['email'] as String?,
      userName: profile?['display_name'] as String?,
      userAvatar: profile?['avatar_url'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'workspace_id': workspaceId,
      'user_id': userId,
      'role': role,
      'joined_at': joinedAt.toIso8601String(),
    };
  }

  bool get isOwner => role == 'owner';
  bool get isAdmin => role == 'admin' || role == 'owner';
}

/// Workspace invite model
class WorkspaceInvite {
  final String id;
  final String workspaceId;
  final String invitedEmail;
  final String invitedByUserId;
  final String status; // 'pending', 'accepted', 'declined', 'expired'
  final DateTime createdAt;
  final DateTime expiresAt;
  final String? inviteCode;

  WorkspaceInvite({
    required this.id,
    required this.workspaceId,
    required this.invitedEmail,
    required this.invitedByUserId,
    required this.status,
    required this.createdAt,
    required this.expiresAt,
    this.inviteCode,
  });

  factory WorkspaceInvite.fromMap(Map<String, dynamic> map) {
    return WorkspaceInvite(
      id: map['id'] as String,
      workspaceId: map['workspace_id'] as String,
      invitedEmail: map['invited_email'] as String,
      invitedByUserId: map['invited_by_user_id'] as String,
      status: map['status'] as String,
      createdAt: DateTime.parse(map['created_at'] as String),
      expiresAt: DateTime.parse(map['expires_at'] as String),
      inviteCode: map['invite_code'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'workspace_id': workspaceId,
      'invited_email': invitedEmail,
      'invited_by_user_id': invitedByUserId,
      'status': status,
      'created_at': createdAt.toIso8601String(),
      'expires_at': expiresAt.toIso8601String(),
      'invite_code': inviteCode,
    };
  }

  bool get isPending => status == 'pending';
  bool get isExpired => DateTime.now().isAfter(expiresAt) || status == 'expired';
}

/// Workspace service for Supabase operations
class WorkspaceService {
  final SupabaseClient _client = Supabase.instance.client;

  /// Get all workspaces for the current user
  Future<List<Workspace>> getWorkspaces() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return [];

    // Get workspaces where user is a member
    final response = await _client
        .from('workspace_members')
        .select('workspace_id, workspaces(*)')
        .eq('user_id', userId);

    final List<Workspace> workspaces = [];
    for (final item in response) {
      final workspaceData = item['workspaces'] as Map<String, dynamic>?;
      if (workspaceData != null) {
        workspaces.add(Workspace.fromMap(workspaceData));
      }
    }

    return workspaces;
  }

  /// Get a single workspace by ID
  Future<Workspace?> getWorkspace(String workspaceId) async {
    final response = await _client
        .from('workspaces')
        .select()
        .eq('id', workspaceId)
        .maybeSingle();

    if (response == null) return null;
    return Workspace.fromMap(response);
  }

  /// Create a new workspace
  Future<Workspace> createWorkspace({
    required String name,
    String? description,
    String? imageUrl,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw Exception('User not authenticated');
    }

    final now = DateTime.now().toUtc();
    final workspaceData = {
      'name': name,
      'description': description,
      'owner_id': userId,
      'image_url': imageUrl,
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
    };

    final response = await _client
        .from('workspaces')
        .insert(workspaceData)
        .select()
        .single();

    final workspace = Workspace.fromMap(response);

    // Add owner as a member
    await _client.from('workspace_members').insert({
      'workspace_id': workspace.id,
      'user_id': userId,
      'role': 'owner',
      'joined_at': now.toIso8601String(),
    });

    return workspace;
  }

  /// Update a workspace
  Future<Workspace> updateWorkspace({
    required String workspaceId,
    String? name,
    String? description,
    String? imageUrl,
  }) async {
    final updateData = <String, dynamic>{
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };

    if (name != null) updateData['name'] = name;
    if (description != null) updateData['description'] = description;
    if (imageUrl != null) updateData['image_url'] = imageUrl;

    final response = await _client
        .from('workspaces')
        .update(updateData)
        .eq('id', workspaceId)
        .select()
        .single();

    return Workspace.fromMap(response);
  }

  /// Delete a workspace
  Future<void> deleteWorkspace(String workspaceId) async {
    await _client.from('workspaces').delete().eq('id', workspaceId);
  }

  /// Get workspace members
  Future<List<WorkspaceMember>> getMembers(String workspaceId) async {
    final response = await _client
        .from('workspace_members')
        .select('*, profiles(*)')
        .eq('workspace_id', workspaceId);

    return response.map<WorkspaceMember>((m) => WorkspaceMember.fromMap(m)).toList();
  }

  /// Remove a member from workspace
  Future<void> removeMember(String workspaceId, String userId) async {
    await _client
        .from('workspace_members')
        .delete()
        .eq('workspace_id', workspaceId)
        .eq('user_id', userId);
  }

  /// Send workspace invite
  Future<WorkspaceInvite> sendInvite({
    required String workspaceId,
    required String email,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw Exception('User not authenticated');
    }

    final now = DateTime.now().toUtc();
    final expiresAt = now.add(const Duration(days: 7)); // Invite expires in 7 days
    
    // Generate a unique invite code
    final inviteCode = DateTime.now().millisecondsSinceEpoch.toRadixString(36);

    final inviteData = {
      'workspace_id': workspaceId,
      'invited_email': email.toLowerCase().trim(),
      'invited_by_user_id': userId,
      'status': 'pending',
      'created_at': now.toIso8601String(),
      'expires_at': expiresAt.toIso8601String(),
      'invite_code': inviteCode,
    };

    final response = await _client
        .from('workspace_invites')
        .insert(inviteData)
        .select()
        .single();

    return WorkspaceInvite.fromMap(response);
  }

  /// Get pending invites for a workspace
  Future<List<WorkspaceInvite>> getPendingInvites(String workspaceId) async {
    final response = await _client
        .from('workspace_invites')
        .select()
        .eq('workspace_id', workspaceId)
        .eq('status', 'pending');

    return response.map<WorkspaceInvite>((i) => WorkspaceInvite.fromMap(i)).toList();
  }

  /// Get invites for current user's email
  Future<List<WorkspaceInvite>> getMyInvites() async {
    final userEmail = _client.auth.currentUser?.email;
    if (userEmail == null) return [];

    final response = await _client
        .from('workspace_invites')
        .select()
        .eq('invited_email', userEmail.toLowerCase())
        .eq('status', 'pending');

    return response.map<WorkspaceInvite>((i) => WorkspaceInvite.fromMap(i)).toList();
  }

  /// Accept an invite
  Future<void> acceptInvite(String inviteId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw Exception('User not authenticated');
    }

    // Get the invite
    final invite = await _client
        .from('workspace_invites')
        .select()
        .eq('id', inviteId)
        .single();

    final workspaceId = invite['workspace_id'] as String;

    // Update invite status
    await _client
        .from('workspace_invites')
        .update({'status': 'accepted'})
        .eq('id', inviteId);

    // Add user as member
    await _client.from('workspace_members').insert({
      'workspace_id': workspaceId,
      'user_id': userId,
      'role': 'member',
      'joined_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  /// Decline an invite
  Future<void> declineInvite(String inviteId) async {
    await _client
        .from('workspace_invites')
        .update({'status': 'declined'})
        .eq('id', inviteId);
  }

  /// Cancel/revoke an invite
  Future<void> cancelInvite(String inviteId) async {
    await _client.from('workspace_invites').delete().eq('id', inviteId);
  }

  /// Leave a workspace
  Future<void> leaveWorkspace(String workspaceId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw Exception('User not authenticated');
    }

    await _client
        .from('workspace_members')
        .delete()
        .eq('workspace_id', workspaceId)
        .eq('user_id', userId);
  }
}
