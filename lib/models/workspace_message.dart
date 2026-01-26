import 'package:supabase_flutter/supabase_flutter.dart';

/// Chat message model for workspace chat
class WorkspaceMessage {
  final String id;
  final String workspaceId;
  final String userId;
  final String content;
  final String? imageUrl;
  final DateTime createdAt;
  final DateTime? editedAt;
  final bool isDeleted;
  
  // User info (populated from join)
  final String? userName;
  final String? userAvatar;

  WorkspaceMessage({
    required this.id,
    required this.workspaceId,
    required this.userId,
    required this.content,
    this.imageUrl,
    required this.createdAt,
    this.editedAt,
    this.isDeleted = false,
    this.userName,
    this.userAvatar,
  });

  factory WorkspaceMessage.fromMap(Map<String, dynamic> map) {
    // Handle nested profile data if present
    final profile = map['profiles'] as Map<String, dynamic>?;
    
    return WorkspaceMessage(
      id: map['id'] as String,
      workspaceId: map['workspace_id'] as String,
      userId: map['user_id'] as String,
      content: map['content'] as String,
      imageUrl: map['image_url'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
      editedAt: map['edited_at'] != null 
          ? DateTime.parse(map['edited_at'] as String) 
          : null,
      isDeleted: map['is_deleted'] as bool? ?? false,
      userName: profile?['display_name'] as String?,
      userAvatar: profile?['avatar_url'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'workspace_id': workspaceId,
      'user_id': userId,
      'content': content,
      'image_url': imageUrl,
      'created_at': createdAt.toIso8601String(),
      'edited_at': editedAt?.toIso8601String(),
      'is_deleted': isDeleted,
    };
  }

  bool get isCurrentUser {
    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
    return userId == currentUserId;
  }
}

/// Chat service for workspace messages using Supabase realtime
class WorkspaceChatService {
  final SupabaseClient _client = Supabase.instance.client;

  /// Get chat messages for a workspace (paginated)
  Future<List<WorkspaceMessage>> getMessages(
    String workspaceId, {
    int limit = 50,
    DateTime? before,
  }) async {
    var query = _client
        .from('workspace_messages')
        .select('*, profiles(*)')
        .eq('workspace_id', workspaceId)
        .eq('is_deleted', false)
        .order('created_at', ascending: false)
        .limit(limit);

    if (before != null) {
      query = query.lt('created_at', before.toIso8601String());
    }

    final response = await query;
    return response.map<WorkspaceMessage>((m) => WorkspaceMessage.fromMap(m)).toList();
  }

  /// Send a chat message
  Future<WorkspaceMessage> sendMessage({
    required String workspaceId,
    required String content,
    String? imageUrl,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw Exception('User not authenticated');
    }

    final messageData = {
      'workspace_id': workspaceId,
      'user_id': userId,
      'content': content,
      'image_url': imageUrl,
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'is_deleted': false,
    };

    final response = await _client
        .from('workspace_messages')
        .insert(messageData)
        .select('*, profiles(*)')
        .single();

    return WorkspaceMessage.fromMap(response);
  }

  /// Edit a message
  Future<WorkspaceMessage> editMessage({
    required String messageId,
    required String content,
  }) async {
    final response = await _client
        .from('workspace_messages')
        .update({
          'content': content,
          'edited_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', messageId)
        .select('*, profiles(*)')
        .single();

    return WorkspaceMessage.fromMap(response);
  }

  /// Soft delete a message
  Future<void> deleteMessage(String messageId) async {
    await _client
        .from('workspace_messages')
        .update({'is_deleted': true})
        .eq('id', messageId);
  }

  /// Subscribe to new messages in a workspace
  RealtimeChannel subscribeToMessages(
    String workspaceId, {
    required void Function(WorkspaceMessage message) onNewMessage,
    void Function(WorkspaceMessage message)? onMessageUpdated,
    void Function(String messageId)? onMessageDeleted,
  }) {
    return _client
        .channel('workspace_messages:$workspaceId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'workspace_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'workspace_id',
            value: workspaceId,
          ),
          callback: (payload) async {
            // Fetch the complete message with profile
            final response = await _client
                .from('workspace_messages')
                .select('*, profiles(*)')
                .eq('id', payload.newRecord['id'])
                .single();
            onNewMessage(WorkspaceMessage.fromMap(response));
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'workspace_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'workspace_id',
            value: workspaceId,
          ),
          callback: (payload) async {
            if (payload.newRecord['is_deleted'] == true) {
              onMessageDeleted?.call(payload.newRecord['id'] as String);
            } else {
              final response = await _client
                  .from('workspace_messages')
                  .select('*, profiles(*)')
                  .eq('id', payload.newRecord['id'])
                  .single();
              onMessageUpdated?.call(WorkspaceMessage.fromMap(response));
            }
          },
        )
        .subscribe();
  }

  /// Unsubscribe from messages
  Future<void> unsubscribeFromMessages(RealtimeChannel channel) async {
    await _client.removeChannel(channel);
  }
}
