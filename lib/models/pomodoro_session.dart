import 'package:supabase_flutter/supabase_flutter.dart';

/// Pomodoro session status
enum PomodoroStatus {
  idle,
  focusing,
  shortBreak,
  longBreak,
  paused,
  completed,
}

/// Pomodoro session model
class PomodoroSession {
  final String id;
  final String workspaceId;
  final String startedByUserId;
  final int focusDuration; // in minutes
  final int shortBreakDuration; // in minutes
  final int longBreakDuration; // in minutes
  final int sessionsBeforeLongBreak;
  final int completedSessions;
  final PomodoroStatus status;
  final DateTime? startedAt;
  final DateTime? pausedAt;
  final DateTime createdAt;
  
  // Computed remaining time
  final int? remainingSeconds;

  PomodoroSession({
    required this.id,
    required this.workspaceId,
    required this.startedByUserId,
    this.focusDuration = 25,
    this.shortBreakDuration = 5,
    this.longBreakDuration = 15,
    this.sessionsBeforeLongBreak = 4,
    this.completedSessions = 0,
    this.status = PomodoroStatus.idle,
    this.startedAt,
    this.pausedAt,
    required this.createdAt,
    this.remainingSeconds,
  });

  factory PomodoroSession.fromMap(Map<String, dynamic> map) {
    return PomodoroSession(
      id: map['id'] as String,
      workspaceId: map['workspace_id'] as String,
      startedByUserId: map['started_by_user_id'] as String,
      focusDuration: map['focus_duration'] as int? ?? 25,
      shortBreakDuration: map['short_break_duration'] as int? ?? 5,
      longBreakDuration: map['long_break_duration'] as int? ?? 15,
      sessionsBeforeLongBreak: map['sessions_before_long_break'] as int? ?? 4,
      completedSessions: map['completed_sessions'] as int? ?? 0,
      status: _parseStatus(map['status'] as String?),
      startedAt: map['started_at'] != null 
          ? DateTime.parse(map['started_at'] as String) 
          : null,
      pausedAt: map['paused_at'] != null 
          ? DateTime.parse(map['paused_at'] as String) 
          : null,
      createdAt: DateTime.parse(map['created_at'] as String),
      remainingSeconds: map['remaining_seconds'] as int?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'workspace_id': workspaceId,
      'started_by_user_id': startedByUserId,
      'focus_duration': focusDuration,
      'short_break_duration': shortBreakDuration,
      'long_break_duration': longBreakDuration,
      'sessions_before_long_break': sessionsBeforeLongBreak,
      'completed_sessions': completedSessions,
      'status': status.name,
      'started_at': startedAt?.toIso8601String(),
      'paused_at': pausedAt?.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
      'remaining_seconds': remainingSeconds,
    };
  }

  static PomodoroStatus _parseStatus(String? status) {
    if (status == null) return PomodoroStatus.idle;
    return PomodoroStatus.values.firstWhere(
      (s) => s.name == status,
      orElse: () => PomodoroStatus.idle,
    );
  }

  /// Get current phase duration in minutes
  int get currentPhaseDuration {
    switch (status) {
      case PomodoroStatus.focusing:
        return focusDuration;
      case PomodoroStatus.shortBreak:
        return shortBreakDuration;
      case PomodoroStatus.longBreak:
        return longBreakDuration;
      default:
        return focusDuration;
    }
  }

  /// Get current phase duration in seconds
  int get currentPhaseSeconds => currentPhaseDuration * 60;

  /// Check if should take long break
  bool get shouldTakeLongBreak {
    return completedSessions > 0 && 
           completedSessions % sessionsBeforeLongBreak == 0;
  }

  /// Get status display text
  String get statusText {
    switch (status) {
      case PomodoroStatus.idle:
        return 'Ready to Focus';
      case PomodoroStatus.focusing:
        return 'Focus Time';
      case PomodoroStatus.shortBreak:
        return 'Short Break';
      case PomodoroStatus.longBreak:
        return 'Long Break';
      case PomodoroStatus.paused:
        return 'Paused';
      case PomodoroStatus.completed:
        return 'Session Completed';
    }
  }

  bool get isActive => 
      status == PomodoroStatus.focusing || 
      status == PomodoroStatus.shortBreak || 
      status == PomodoroStatus.longBreak;

  bool get isPaused => status == PomodoroStatus.paused;
  bool get isFocusing => status == PomodoroStatus.focusing;
  bool get isBreak => 
      status == PomodoroStatus.shortBreak || 
      status == PomodoroStatus.longBreak;

  PomodoroSession copyWith({
    String? id,
    String? workspaceId,
    String? startedByUserId,
    int? focusDuration,
    int? shortBreakDuration,
    int? longBreakDuration,
    int? sessionsBeforeLongBreak,
    int? completedSessions,
    PomodoroStatus? status,
    DateTime? startedAt,
    DateTime? pausedAt,
    DateTime? createdAt,
    int? remainingSeconds,
  }) {
    return PomodoroSession(
      id: id ?? this.id,
      workspaceId: workspaceId ?? this.workspaceId,
      startedByUserId: startedByUserId ?? this.startedByUserId,
      focusDuration: focusDuration ?? this.focusDuration,
      shortBreakDuration: shortBreakDuration ?? this.shortBreakDuration,
      longBreakDuration: longBreakDuration ?? this.longBreakDuration,
      sessionsBeforeLongBreak: sessionsBeforeLongBreak ?? this.sessionsBeforeLongBreak,
      completedSessions: completedSessions ?? this.completedSessions,
      status: status ?? this.status,
      startedAt: startedAt ?? this.startedAt,
      pausedAt: pausedAt ?? this.pausedAt,
      createdAt: createdAt ?? this.createdAt,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
    );
  }
}

/// Pomodoro service for session management
class PomodoroService {
  final SupabaseClient _client = Supabase.instance.client;

  /// Get active pomodoro session for a workspace
  Future<PomodoroSession?> getActiveSession(String workspaceId) async {
    final response = await _client
        .from('pomodoro_sessions')
        .select()
        .eq('workspace_id', workspaceId)
        .inFilter('status', ['focusing', 'shortBreak', 'longBreak', 'paused'])
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();

    if (response == null) return null;
    return PomodoroSession.fromMap(response);
  }

  /// Create a new pomodoro session
  Future<PomodoroSession> createSession({
    required String workspaceId,
    int focusDuration = 25,
    int shortBreakDuration = 5,
    int longBreakDuration = 15,
    int sessionsBeforeLongBreak = 4,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw Exception('User not authenticated');
    }

    final sessionData = {
      'workspace_id': workspaceId,
      'started_by_user_id': userId,
      'focus_duration': focusDuration,
      'short_break_duration': shortBreakDuration,
      'long_break_duration': longBreakDuration,
      'sessions_before_long_break': sessionsBeforeLongBreak,
      'completed_sessions': 0,
      'status': PomodoroStatus.idle.name,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };

    final response = await _client
        .from('pomodoro_sessions')
        .insert(sessionData)
        .select()
        .single();

    return PomodoroSession.fromMap(response);
  }

  /// Start focusing
  Future<PomodoroSession> startFocus(String sessionId) async {
    final response = await _client
        .from('pomodoro_sessions')
        .update({
          'status': PomodoroStatus.focusing.name,
          'started_at': DateTime.now().toUtc().toIso8601String(),
          'paused_at': null,
          'remaining_seconds': null,
        })
        .eq('id', sessionId)
        .select()
        .single();

    return PomodoroSession.fromMap(response);
  }

  /// Start break (short or long)
  Future<PomodoroSession> startBreak(String sessionId, {required bool isLong}) async {
    final status = isLong ? PomodoroStatus.longBreak : PomodoroStatus.shortBreak;
    
    final response = await _client
        .from('pomodoro_sessions')
        .update({
          'status': status.name,
          'started_at': DateTime.now().toUtc().toIso8601String(),
          'paused_at': null,
          'remaining_seconds': null,
        })
        .eq('id', sessionId)
        .select()
        .single();

    return PomodoroSession.fromMap(response);
  }

  /// Pause session
  Future<PomodoroSession> pauseSession(String sessionId, int remainingSeconds) async {
    final response = await _client
        .from('pomodoro_sessions')
        .update({
          'status': PomodoroStatus.paused.name,
          'paused_at': DateTime.now().toUtc().toIso8601String(),
          'remaining_seconds': remainingSeconds,
        })
        .eq('id', sessionId)
        .select()
        .single();

    return PomodoroSession.fromMap(response);
  }

  /// Resume session
  Future<PomodoroSession> resumeSession(String sessionId, PomodoroStatus previousStatus) async {
    final response = await _client
        .from('pomodoro_sessions')
        .update({
          'status': previousStatus.name,
          'started_at': DateTime.now().toUtc().toIso8601String(),
          'paused_at': null,
        })
        .eq('id', sessionId)
        .select()
        .single();

    return PomodoroSession.fromMap(response);
  }

  /// Complete focus session
  Future<PomodoroSession> completeFocusSession(String sessionId, int currentCompletedSessions) async {
    final response = await _client
        .from('pomodoro_sessions')
        .update({
          'completed_sessions': currentCompletedSessions + 1,
          'status': PomodoroStatus.idle.name,
          'started_at': null,
          'remaining_seconds': null,
        })
        .eq('id', sessionId)
        .select()
        .single();

    return PomodoroSession.fromMap(response);
  }

  /// Complete break
  Future<PomodoroSession> completeBreak(String sessionId) async {
    final response = await _client
        .from('pomodoro_sessions')
        .update({
          'status': PomodoroStatus.idle.name,
          'started_at': null,
          'remaining_seconds': null,
        })
        .eq('id', sessionId)
        .select()
        .single();

    return PomodoroSession.fromMap(response);
  }

  /// Reset session
  Future<PomodoroSession> resetSession(String sessionId) async {
    final response = await _client
        .from('pomodoro_sessions')
        .update({
          'status': PomodoroStatus.idle.name,
          'completed_sessions': 0,
          'started_at': null,
          'paused_at': null,
          'remaining_seconds': null,
        })
        .eq('id', sessionId)
        .select()
        .single();

    return PomodoroSession.fromMap(response);
  }

  /// Delete session
  Future<void> deleteSession(String sessionId) async {
    await _client.from('pomodoro_sessions').delete().eq('id', sessionId);
  }

  /// Subscribe to session updates
  RealtimeChannel subscribeToSession(
    String workspaceId, {
    required void Function(PomodoroSession session) onUpdate,
  }) {
    return _client
        .channel('pomodoro_session:$workspaceId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'pomodoro_sessions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'workspace_id',
            value: workspaceId,
          ),
          callback: (payload) {
            if (payload.newRecord.isNotEmpty) {
              onUpdate(PomodoroSession.fromMap(payload.newRecord));
            }
          },
        )
        .subscribe();
  }

  /// Unsubscribe from session
  Future<void> unsubscribeFromSession(RealtimeChannel channel) async {
    await _client.removeChannel(channel);
  }
}
