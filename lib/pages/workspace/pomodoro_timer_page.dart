import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gap/gap.dart';
import 'package:studions/models/pomodoro_session.dart';
import 'package:studions/theme/app_theme.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Fullscreen landscape pomodoro timer for distraction-free focus sessions
class PomodoroTimerPage extends StatefulWidget {
  final String workspaceId;
  final String workspaceName;

  const PomodoroTimerPage({
    super.key,
    required this.workspaceId,
    required this.workspaceName,
  });

  @override
  State<PomodoroTimerPage> createState() => _PomodoroTimerPageState();
}

class _PomodoroTimerPageState extends State<PomodoroTimerPage>
    with SingleTickerProviderStateMixin {
  final PomodoroService _pomodoroService = PomodoroService();
  
  PomodoroSession? _session;
  Timer? _timer;
  int _remainingSeconds = 0;
  bool _isLoading = true;
  
  // Settings
  int _focusDuration = 25;
  int _shortBreakDuration = 5;
  int _longBreakDuration = 15;
  int _sessionsBeforeLongBreak = 4;
  
  // Previous status for resume
  PomodoroStatus _previousStatus = PomodoroStatus.focusing;

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    
    // Set landscape orientation and hide system UI for immersive experience
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    
    // Keep screen awake
    WakelockPlus.enable();
    
    // Setup pulse animation
    _pulseController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    );
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.05).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    
    _loadSession();
  }

  @override
  void dispose() {
    // Restore orientation and system UI
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    
    // Allow screen to sleep
    WakelockPlus.disable();
    
    _timer?.cancel();
    _pulseController.dispose();
    
    super.dispose();
  }

  Future<void> _loadSession() async {
    setState(() => _isLoading = true);
    
    try {
      var session = await _pomodoroService.getActiveSession(widget.workspaceId);
      
      if (session == null) {
        // Create new session
        session = await _pomodoroService.createSession(
          workspaceId: widget.workspaceId,
          focusDuration: _focusDuration,
          shortBreakDuration: _shortBreakDuration,
          longBreakDuration: _longBreakDuration,
          sessionsBeforeLongBreak: _sessionsBeforeLongBreak,
        );
      }
      
      setState(() {
        _session = session;
        _focusDuration = session!.focusDuration;
        _shortBreakDuration = session.shortBreakDuration;
        _longBreakDuration = session.longBreakDuration;
        _sessionsBeforeLongBreak = session.sessionsBeforeLongBreak;
        _remainingSeconds = session.remainingSeconds ?? session.focusDuration * 60;
        _isLoading = false;
      });
      
      // If session is active, start timer
      if (session.isActive) {
        _calculateRemainingTime();
        _startTimer();
        _pulseController.repeat(reverse: true);
      }
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading session: $e')),
        );
      }
    }
  }

  void _calculateRemainingTime() {
    if (_session == null || _session!.startedAt == null) return;
    
    final elapsed = DateTime.now().difference(_session!.startedAt!).inSeconds;
    final totalSeconds = _session!.currentPhaseSeconds;
    
    _remainingSeconds = (totalSeconds - elapsed).clamp(0, totalSeconds);
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {
        if (_remainingSeconds > 0) {
          _remainingSeconds--;
        } else {
          _onTimerComplete();
        }
      });
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _onTimerComplete() {
    _stopTimer();
    _pulseController.stop();
    
    // Play completion sound or vibration here if needed
    HapticFeedback.heavyImpact();
    
    if (_session!.isFocusing) {
      // Complete focus session
      _completeFocusSession();
    } else if (_session!.isBreak) {
      // Complete break
      _completeBreak();
    }
  }

  Future<void> _startFocus() async {
    if (_session == null) return;
    
    try {
      final updated = await _pomodoroService.startFocus(_session!.id);
      setState(() {
        _session = updated;
        _remainingSeconds = updated.focusDuration * 60;
        _previousStatus = PomodoroStatus.focusing;
      });
      _startTimer();
      _pulseController.repeat(reverse: true);
    } catch (e) {
      _showError('Error starting focus: $e');
    }
  }

  Future<void> _startBreak() async {
    if (_session == null) return;
    
    final isLong = _session!.shouldTakeLongBreak;
    
    try {
      final updated = await _pomodoroService.startBreak(_session!.id, isLong: isLong);
      setState(() {
        _session = updated;
        _remainingSeconds = isLong 
            ? updated.longBreakDuration * 60 
            : updated.shortBreakDuration * 60;
        _previousStatus = isLong ? PomodoroStatus.longBreak : PomodoroStatus.shortBreak;
      });
      _startTimer();
      _pulseController.repeat(reverse: true);
    } catch (e) {
      _showError('Error starting break: $e');
    }
  }

  Future<void> _pauseSession() async {
    if (_session == null) return;
    
    try {
      _previousStatus = _session!.status;
      final updated = await _pomodoroService.pauseSession(
        _session!.id,
        _remainingSeconds,
      );
      setState(() => _session = updated);
      _stopTimer();
      _pulseController.stop();
    } catch (e) {
      _showError('Error pausing: $e');
    }
  }

  Future<void> _resumeSession() async {
    if (_session == null) return;
    
    try {
      final updated = await _pomodoroService.resumeSession(
        _session!.id,
        _previousStatus,
      );
      setState(() => _session = updated);
      _startTimer();
      _pulseController.repeat(reverse: true);
    } catch (e) {
      _showError('Error resuming: $e');
    }
  }

  Future<void> _completeFocusSession() async {
    if (_session == null) return;
    
    try {
      final updated = await _pomodoroService.completeFocusSession(
        _session!.id,
        _session!.completedSessions,
      );
      setState(() {
        _session = updated;
        _remainingSeconds = updated.focusDuration * 60;
      });
      
      // Show completion dialog
      _showPhaseCompleteDialog(
        title: 'Focus Session Complete!',
        message: 'Great job! You completed ${updated.completedSessions} focus session(s).',
        actionLabel: updated.shouldTakeLongBreak ? 'Take Long Break' : 'Take Break',
        onAction: _startBreak,
      );
    } catch (e) {
      _showError('Error completing session: $e');
    }
  }

  Future<void> _completeBreak() async {
    if (_session == null) return;
    
    try {
      final updated = await _pomodoroService.completeBreak(_session!.id);
      setState(() {
        _session = updated;
        _remainingSeconds = updated.focusDuration * 60;
      });
      
      // Show break complete dialog
      _showPhaseCompleteDialog(
        title: 'Break Complete!',
        message: 'Ready to focus again?',
        actionLabel: 'Start Focus',
        onAction: _startFocus,
      );
    } catch (e) {
      _showError('Error completing break: $e');
    }
  }

  Future<void> _resetSession() async {
    if (_session == null) return;
    
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset Session'),
        content: const Text('This will reset all progress. Continue?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final updated = await _pomodoroService.resetSession(_session!.id);
      setState(() {
        _session = updated;
        _remainingSeconds = updated.focusDuration * 60;
      });
      _stopTimer();
      _pulseController.stop();
    } catch (e) {
      _showError('Error resetting: $e');
    }
  }

  void _showPhaseCompleteDialog({
    required String title,
    required String message,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
            },
            child: const Text('Skip'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              onAction();
            },
            child: Text(actionLabel),
          ),
        ],
      ),
    );
  }

  void _showError(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  void _showSettings() {
    showDialog(
      context: context,
      builder: (context) => _SettingsDialog(
        focusDuration: _focusDuration,
        shortBreakDuration: _shortBreakDuration,
        longBreakDuration: _longBreakDuration,
        sessionsBeforeLongBreak: _sessionsBeforeLongBreak,
        onSave: (focus, shortBreak, longBreak, sessions) async {
          setState(() {
            _focusDuration = focus;
            _shortBreakDuration = shortBreak;
            _longBreakDuration = longBreak;
            _sessionsBeforeLongBreak = sessions;
          });
          
          if (_session != null && _session!.status == PomodoroStatus.idle) {
            // Create new session with updated settings
            try {
              final session = await _pomodoroService.createSession(
                workspaceId: widget.workspaceId,
                focusDuration: focus,
                shortBreakDuration: shortBreak,
                longBreakDuration: longBreak,
                sessionsBeforeLongBreak: sessions,
              );
              setState(() {
                _session = session;
                _remainingSeconds = session.focusDuration * 60;
              });
            } catch (e) {
              _showError('Error updating settings: $e');
            }
          }
        },
      ),
    );
  }

  String _formatTime(int seconds) {
    final mins = (seconds ~/ 60).toString().padLeft(2, '0');
    final secs = (seconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  Color get _currentPhaseColor {
    switch (_session?.status) {
      case PomodoroStatus.focusing:
        return AppColors.primaryGreen;
      case PomodoroStatus.shortBreak:
      case PomodoroStatus.longBreak:
        return const Color(0xFF3498DB); // Blue for breaks
      case PomodoroStatus.paused:
        return AppColors.warning;
      default:
        return AppColors.primaryGreen;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppColors.backgroundDark,
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: GestureDetector(
          onTap: () {
            // Show controls briefly on tap
          },
          child: Stack(
            children: [
              // Main timer display
              Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Status text
                    Text(
                      _session?.statusText ?? 'Ready to Focus',
                      style: TextStyle(
                        fontFamily: AppTypography.headingFontFamily,
                        fontSize: 28,
                        fontWeight: FontWeight.w500,
                        color: _currentPhaseColor,
                        letterSpacing: 2,
                      ),
                    ),
                    const Gap(24),
                    
                    // Timer
                    AnimatedBuilder(
                      animation: _pulseAnimation,
                      builder: (context, child) {
                        return Transform.scale(
                          scale: _session?.isActive == true 
                              ? _pulseAnimation.value 
                              : 1.0,
                          child: Container(
                            width: 320,
                            height: 320,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _currentPhaseColor.withOpacity(0.3),
                                width: 4,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: _currentPhaseColor.withOpacity(0.2),
                                  blurRadius: 60,
                                  spreadRadius: 10,
                                ),
                              ],
                            ),
                            child: Center(
                              child: Text(
                                _formatTime(_remainingSeconds),
                                style: TextStyle(
                                  fontFamily: AppTypography.headingFontFamily,
                                  fontSize: 96,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textPrimary,
                                  letterSpacing: 4,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    
                    const Gap(24),
                    
                    // Completed sessions indicator
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(_sessionsBeforeLongBreak, (index) {
                        final completed = index < (_session?.completedSessions ?? 0);
                        return Container(
                          width: 12,
                          height: 12,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: completed 
                                ? AppColors.primaryGreen 
                                : AppColors.border,
                          ),
                        );
                      }),
                    ),
                    
                    const Gap(48),
                    
                    // Control buttons
                    _buildControls(),
                  ],
                ),
              ),
              
              // Top bar
              Positioned(
                top: 16,
                left: 16,
                right: 16,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.close, size: 28),
                      color: AppColors.textSecondary,
                      onPressed: () => Navigator.pop(context),
                    ),
                    Text(
                      widget.workspaceName,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.refresh, size: 24),
                          color: AppColors.textSecondary,
                          onPressed: _resetSession,
                          tooltip: 'Reset',
                        ),
                        IconButton(
                          icon: const Icon(Icons.settings_outlined, size: 24),
                          color: AppColors.textSecondary,
                          onPressed: _showSettings,
                          tooltip: 'Settings',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildControls() {
    final session = _session;
    if (session == null) return const SizedBox();

    switch (session.status) {
      case PomodoroStatus.idle:
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _buildControlButton(
              icon: Icons.play_arrow,
              label: 'Start Focus',
              onPressed: _startFocus,
              isPrimary: true,
            ),
          ],
        );
        
      case PomodoroStatus.focusing:
      case PomodoroStatus.shortBreak:
      case PomodoroStatus.longBreak:
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _buildControlButton(
              icon: Icons.pause,
              label: 'Pause',
              onPressed: _pauseSession,
              isPrimary: true,
            ),
          ],
        );
        
      case PomodoroStatus.paused:
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _buildControlButton(
              icon: Icons.play_arrow,
              label: 'Resume',
              onPressed: _resumeSession,
              isPrimary: true,
            ),
          ],
        );
        
      case PomodoroStatus.completed:
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _buildControlButton(
              icon: Icons.refresh,
              label: 'New Session',
              onPressed: _resetSession,
              isPrimary: true,
            ),
          ],
        );
    }
  }

  Widget _buildControlButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    bool isPrimary = false,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8),
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 28),
        label: Text(
          label,
          style: const TextStyle(fontSize: 18),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: isPrimary ? _currentPhaseColor : AppColors.surfaceLight,
          foregroundColor: isPrimary ? AppColors.backgroundDark : AppColors.textPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }
}

/// Settings dialog for pomodoro timer
class _SettingsDialog extends StatefulWidget {
  final int focusDuration;
  final int shortBreakDuration;
  final int longBreakDuration;
  final int sessionsBeforeLongBreak;
  final void Function(int, int, int, int) onSave;

  const _SettingsDialog({
    required this.focusDuration,
    required this.shortBreakDuration,
    required this.longBreakDuration,
    required this.sessionsBeforeLongBreak,
    required this.onSave,
  });

  @override
  State<_SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<_SettingsDialog> {
  late int _focus;
  late int _shortBreak;
  late int _longBreak;
  late int _sessions;

  @override
  void initState() {
    super.initState();
    _focus = widget.focusDuration;
    _shortBreak = widget.shortBreakDuration;
    _longBreak = widget.longBreakDuration;
    _sessions = widget.sessionsBeforeLongBreak;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Timer Settings'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildSlider(
              label: 'Focus Duration',
              value: _focus,
              min: 5,
              max: 60,
              suffix: 'min',
              onChanged: (v) => setState(() => _focus = v),
            ),
            _buildSlider(
              label: 'Short Break',
              value: _shortBreak,
              min: 1,
              max: 15,
              suffix: 'min',
              onChanged: (v) => setState(() => _shortBreak = v),
            ),
            _buildSlider(
              label: 'Long Break',
              value: _longBreak,
              min: 5,
              max: 30,
              suffix: 'min',
              onChanged: (v) => setState(() => _longBreak = v),
            ),
            _buildSlider(
              label: 'Sessions before long break',
              value: _sessions,
              min: 2,
              max: 6,
              suffix: '',
              onChanged: (v) => setState(() => _sessions = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () {
            widget.onSave(_focus, _shortBreak, _longBreak, _sessions);
            Navigator.pop(context);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }

  Widget _buildSlider({
    required String label,
    required int value,
    required int min,
    required int max,
    required String suffix,
    required void Function(int) onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label),
              Text(
                '$value $suffix',
                style: const TextStyle(
                  color: AppColors.primaryGreen,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          Slider(
            value: value.toDouble(),
            min: min.toDouble(),
            max: max.toDouble(),
            divisions: max - min,
            onChanged: (v) => onChanged(v.round()),
          ),
        ],
      ),
    );
  }
}
