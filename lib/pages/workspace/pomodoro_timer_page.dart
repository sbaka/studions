import 'dart:async';
import 'dart:math' as math;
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
    with TickerProviderStateMixin {
  final PomodoroService _pomodoroService = PomodoroService();

  PomodoroSession? _session;
  Timer? _timer;
  int _remainingSeconds = 0;
  int _totalPhaseSeconds = 0;
  bool _isLoading = true;
  bool _showControls = true;

  // Settings
  int _focusDuration = 25;
  int _shortBreakDuration = 5;
  int _longBreakDuration = 15;
  int _sessionsBeforeLongBreak = 4;

  // Orientation
  bool _isLandscape = true;

  // Previous status for resume
  PomodoroStatus _previousStatus = PomodoroStatus.focusing;

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  late AnimationController _progressController;

  @override
  void initState() {
    super.initState();

    // Set initial orientation and hide system UI for immersive experience
    _setOrientation(landscape: true);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    // Keep screen awake
    WakelockPlus.enable();

    // Setup pulse animation for active timer
    _pulseController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    );
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.02).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    // Setup progress animation for smooth progress ring
    _progressController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _loadSession();
  }

  void _setOrientation({required bool landscape}) {
    setState(() => _isLandscape = landscape);
    if (landscape) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
    }
  }

  void _toggleOrientation() {
    _setOrientation(landscape: !_isLandscape);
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
    _progressController.dispose();

    super.dispose();
  }

  Future<void> _loadSession() async {
    setState(() => _isLoading = true);

    try {
      var session = await _pomodoroService.getActiveSession(widget.workspaceId);

      session ??= await _pomodoroService.createSession(
        workspaceId: widget.workspaceId,
        focusDuration: _focusDuration,
        shortBreakDuration: _shortBreakDuration,
        longBreakDuration: _longBreakDuration,
        sessionsBeforeLongBreak: _sessionsBeforeLongBreak,
      );

      setState(() {
        _session = session;
        _focusDuration = session!.focusDuration;
        _shortBreakDuration = session.shortBreakDuration;
        _longBreakDuration = session.longBreakDuration;
        _sessionsBeforeLongBreak = session.sessionsBeforeLongBreak;
        _totalPhaseSeconds = session.focusDuration * 60;
        _remainingSeconds =
            session.remainingSeconds ?? session.focusDuration * 60;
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
        _totalPhaseSeconds = updated.focusDuration * 60;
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
      final updated =
          await _pomodoroService.startBreak(_session!.id, isLong: isLong);
      setState(() {
        _session = updated;
        _totalPhaseSeconds = isLong
            ? updated.longBreakDuration * 60
            : updated.shortBreakDuration * 60;
        _remainingSeconds = _totalPhaseSeconds;
        _previousStatus =
            isLong ? PomodoroStatus.longBreak : PomodoroStatus.shortBreak;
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
        _totalPhaseSeconds = updated.focusDuration * 60;
        _remainingSeconds = updated.focusDuration * 60;
      });

      // Show completion dialog
      _showPhaseCompleteDialog(
        title: '🎉 Focus Complete!',
        message:
            'Great work! Session ${updated.completedSessions} of $_sessionsBeforeLongBreak completed.',
        actionLabel: updated.shouldTakeLongBreak ? 'Long Break' : 'Short Break',
        onAction: _startBreak,
        secondaryLabel: 'Continue Focus',
        onSecondaryAction: _startFocus,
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
        _totalPhaseSeconds = updated.focusDuration * 60;
        _remainingSeconds = updated.focusDuration * 60;
      });

      // Show break complete dialog
      _showPhaseCompleteDialog(
        title: '☕ Break Over!',
        message: 'Feeling refreshed? Let\'s get back to it!',
        actionLabel: 'Start Focus',
        onAction: _startFocus,
      );
    } catch (e) {
      _showError('Error completing break: $e');
    }
  }

  Future<void> _skipPhase() async {
    if (_session == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Skip Phase?'),
        content: Text(
          _session!.isFocusing
              ? 'Skip this focus session without completing it?'
              : 'End break early and return to focus?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.warning,
            ),
            child: const Text('Skip'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    _stopTimer();
    _pulseController.stop();

    if (_session!.isFocusing) {
      // Don't count as completed, just offer break
      _showPhaseCompleteDialog(
        title: 'Session Skipped',
        message: 'Take a break or start a new focus session?',
        actionLabel: 'Take Break',
        onAction: _startBreak,
        secondaryLabel: 'New Focus',
        onSecondaryAction: _startFocus,
      );
    } else {
      _startFocus();
    }
  }

  Future<void> _resetSession() async {
    if (_session == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Reset Session'),
        content: const Text('This will reset all progress. Continue?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
            ),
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
        _totalPhaseSeconds = updated.focusDuration * 60;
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
    String? secondaryLabel,
    VoidCallback? onSecondaryAction,
  }) {
    HapticFeedback.mediumImpact();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          title,
          style: const TextStyle(fontSize: 24),
          textAlign: TextAlign.center,
        ),
        content: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 16,
            ),
          ),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          if (secondaryLabel != null && onSecondaryAction != null)
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                onSecondaryAction();
              },
              child: Text(secondaryLabel),
            ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              onAction();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: _currentPhaseColor,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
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
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => _SettingsSheet(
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
                _totalPhaseSeconds = session.focusDuration * 60;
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

  double get _progress {
    if (_totalPhaseSeconds == 0) return 0;
    return 1 - (_remainingSeconds / _totalPhaseSeconds);
  }

  Color get _currentPhaseColor {
    switch (_session?.status) {
      case PomodoroStatus.focusing:
        return AppColors.primaryGreen;
      case PomodoroStatus.shortBreak:
        return const Color(0xFF3498DB); // Blue for short breaks
      case PomodoroStatus.longBreak:
        return const Color(0xFF9B59B6); // Purple for long breaks
      case PomodoroStatus.paused:
        return AppColors.warning;
      default:
        return AppColors.primaryGreen;
    }
  }

  Color get _backgroundGradientStart {
    switch (_session?.status) {
      case PomodoroStatus.focusing:
        return AppColors.primaryGreen.withValues(alpha: 0.05);
      case PomodoroStatus.shortBreak:
        return const Color(0xFF3498DB).withValues(alpha: 0.05);
      case PomodoroStatus.longBreak:
        return const Color(0xFF9B59B6).withValues(alpha: 0.05);
      case PomodoroStatus.paused:
        return AppColors.warning.withValues(alpha: 0.03);
      default:
        return Colors.transparent;
    }
  }

  String get _phaseEmoji {
    switch (_session?.status) {
      case PomodoroStatus.focusing:
        return '🎯';
      case PomodoroStatus.shortBreak:
        return '☕';
      case PomodoroStatus.longBreak:
        return '🌴';
      case PomodoroStatus.paused:
        return '⏸️';
      default:
        return '🍅';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppColors.backgroundDark,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: AppColors.primaryGreen),
              const Gap(16),
              Text(
                'Preparing your focus session...',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 500),
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 1.5,
            colors: [
              _backgroundGradientStart,
              AppColors.backgroundDark,
            ],
          ),
        ),
        child: SafeArea(
          child: GestureDetector(
            onTap: () {
              setState(() => _showControls = !_showControls);
            },
            behavior: HitTestBehavior.opaque,
            child: Stack(
              children: [
                // Main timer display
                Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Phase indicator with emoji
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        child: Row(
                          key: ValueKey(_session?.status),
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              _phaseEmoji,
                              style: const TextStyle(fontSize: 32),
                            ),
                            const Gap(12),
                            Text(
                              _session?.statusText ?? 'Ready to Focus',
                              style: TextStyle(
                                fontFamily: AppTypography.headingFontFamily,
                                fontSize: 24,
                                fontWeight: FontWeight.w600,
                                color: _currentPhaseColor,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Gap(32),

                      // Timer with progress ring
                      AnimatedBuilder(
                        animation: _pulseAnimation,
                        builder: (context, child) {
                          return Transform.scale(
                            scale: _session?.isActive == true
                                ? _pulseAnimation.value
                                : 1.0,
                            child: _buildTimerDisplay(),
                          );
                        },
                      ),

                      const Gap(24),

                      // Session progress dots
                      _buildSessionProgress(),

                      const Gap(40),

                      // Control buttons
                      AnimatedOpacity(
                        opacity: _showControls ? 1.0 : 0.3,
                        duration: const Duration(milliseconds: 200),
                        child: _buildControls(),
                      ),
                    ],
                  ),
                ),

                // Top bar with controls
                Positioned(
                  top: 8,
                  left: 16,
                  right: 16,
                  child: AnimatedOpacity(
                    opacity: _showControls ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: _buildTopBar(),
                  ),
                ),

                // Quick action hint at bottom
                if (_session?.isActive == true)
                  Positioned(
                    bottom: 16,
                    left: 0,
                    right: 0,
                    child: AnimatedOpacity(
                      opacity: _showControls ? 0.0 : 0.5,
                      duration: const Duration(milliseconds: 200),
                      child: Center(
                        child: Text(
                          'Tap anywhere to show controls',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTimerDisplay() {
    const double size = 280;
    const double strokeWidth = 8;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Background ring
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              value: 1,
              strokeWidth: strokeWidth,
              backgroundColor: Colors.transparent,
              valueColor: AlwaysStoppedAnimation(
                _currentPhaseColor.withValues(alpha: 0.15),
              ),
            ),
          ),

          // Progress ring
          SizedBox(
            width: size,
            height: size,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: _progress),
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut,
              builder: (context, value, child) {
                return CustomPaint(
                  painter: _ProgressRingPainter(
                    progress: value,
                    color: _currentPhaseColor,
                    strokeWidth: strokeWidth,
                  ),
                );
              },
            ),
          ),

          // Glow effect
          Container(
            width: size - 40,
            height: size - 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: _currentPhaseColor.withValues(alpha: 0.15),
                  blurRadius: 40,
                  spreadRadius: 5,
                ),
              ],
            ),
          ),

          // Timer text
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                _formatTime(_remainingSeconds),
                style: TextStyle(
                  fontFamily: AppTypography.headingFontFamily,
                  fontSize: 72,
                  fontWeight: FontWeight.w300,
                  color: AppColors.textPrimary,
                  letterSpacing: 4,
                  height: 1,
                ),
              ),
              const Gap(8),
              Text(
                _getPhaseTimeInfo(),
                style: TextStyle(
                  fontSize: 14,
                  color: AppColors.textSecondary,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _getPhaseTimeInfo() {
    final totalMins = (_totalPhaseSeconds ~/ 60);
    final elapsedMins = ((_totalPhaseSeconds - _remainingSeconds) ~/ 60);
    return '$elapsedMins of $totalMins min';
  }

  Widget _buildSessionProgress() {
    final completed = _session?.completedSessions ?? 0;

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(_sessionsBeforeLongBreak, (index) {
            final isCompleted = index < completed;
            final isCurrent =
                index == completed && _session?.isFocusing == true;

            return AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: isCurrent ? 24 : 12,
              height: 12,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                color: isCompleted
                    ? AppColors.primaryGreen
                    : isCurrent
                        ? _currentPhaseColor.withValues(alpha: 0.5)
                        : AppColors.border,
                boxShadow: isCompleted
                    ? [
                        BoxShadow(
                          color: AppColors.primaryGreen.withValues(alpha: 0.4),
                          blurRadius: 6,
                        ),
                      ]
                    : null,
              ),
            );
          }),
        ),
        const Gap(8),
        Text(
          '$completed / $_sessionsBeforeLongBreak sessions completed',
          style: TextStyle(
            fontSize: 13,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildTopBar() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // Back button
        _buildIconButton(
          icon: Icons.arrow_back_rounded,
          onPressed: () => Navigator.pop(context),
          tooltip: 'Exit',
        ),

        // Workspace name
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.surface.withValues(alpha: 0.8),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.workspaces_outlined,
                size: 16,
                color: AppColors.textSecondary,
              ),
              const Gap(8),
              Text(
                widget.workspaceName,
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),

        // Settings and reset
        Row(
          children: [
            if (_session?.isActive == true)
              _buildIconButton(
                icon: Icons.skip_next_rounded,
                onPressed: _skipPhase,
                tooltip: 'Skip',
              ),
            _buildIconButton(
              icon: _isLandscape
                  ? Icons.stay_current_portrait_rounded
                  : Icons.stay_current_landscape_rounded,
              onPressed: _toggleOrientation,
              tooltip: _isLandscape ? 'Portrait' : 'Landscape',
            ),
            _buildIconButton(
              icon: Icons.refresh_rounded,
              onPressed: _resetSession,
              tooltip: 'Reset',
            ),
            _buildIconButton(
              icon: Icons.tune_rounded,
              onPressed: _showSettings,
              tooltip: 'Settings',
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildIconButton({
    required IconData icon,
    required VoidCallback onPressed,
    required String tooltip,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surface.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              color: AppColors.textSecondary,
              size: 22,
            ),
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
        return _buildPrimaryButton(
          icon: Icons.play_arrow_rounded,
          label: 'Start Focus',
          onPressed: _startFocus,
        );

      case PomodoroStatus.focusing:
      case PomodoroStatus.shortBreak:
      case PomodoroStatus.longBreak:
        return _buildPrimaryButton(
          icon: Icons.pause_rounded,
          label: 'Pause',
          onPressed: _pauseSession,
        );

      case PomodoroStatus.paused:
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _buildSecondaryButton(
              icon: Icons.stop_rounded,
              label: 'Stop',
              onPressed: _resetSession,
            ),
            const Gap(16),
            _buildPrimaryButton(
              icon: Icons.play_arrow_rounded,
              label: 'Resume',
              onPressed: _resumeSession,
            ),
          ],
        );

      case PomodoroStatus.completed:
        return _buildPrimaryButton(
          icon: Icons.replay_rounded,
          label: 'New Session',
          onPressed: _resetSession,
        );
    }
  }

  Widget _buildPrimaryButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          onPressed();
        },
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                _currentPhaseColor,
                _currentPhaseColor.withValues(alpha: 0.8),
              ],
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: _currentPhaseColor.withValues(alpha: 0.4),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 28),
              const Gap(12),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSecondaryButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          onPressed();
        },
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 18),
          decoration: BoxDecoration(
            color: AppColors.surfaceLight.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: AppColors.border,
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: AppColors.textSecondary, size: 24),
              const Gap(8),
              Text(
                label,
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Custom painter for progress ring with rounded caps
class _ProgressRingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final double strokeWidth;

  _ProgressRingPainter({
    required this.progress,
    required this.color,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;

    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Start from top (-90 degrees)
    const startAngle = -math.pi / 2;
    final sweepAngle = 2 * math.pi * progress;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _ProgressRingPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.color != color;
  }
}

/// Settings bottom sheet for pomodoro timer
class _SettingsSheet extends StatefulWidget {
  final int focusDuration;
  final int shortBreakDuration;
  final int longBreakDuration;
  final int sessionsBeforeLongBreak;
  final void Function(int, int, int, int) onSave;

  const _SettingsSheet({
    required this.focusDuration,
    required this.shortBreakDuration,
    required this.longBreakDuration,
    required this.sessionsBeforeLongBreak,
    required this.onSave,
  });

  @override
  State<_SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<_SettingsSheet> {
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
    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle bar
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(top: 12),
            decoration: BoxDecoration(
              color: AppColors.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // Title
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Icon(
                  Icons.tune_rounded,
                  color: AppColors.primaryGreen,
                  size: 24,
                ),
                const Gap(12),
                const Text(
                  'Timer Settings',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          // Settings list
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                _buildSettingRow(
                  icon: Icons.psychology_rounded,
                  label: 'Focus Duration',
                  value: _focus,
                  unit: 'min',
                  min: 5,
                  max: 60,
                  color: AppColors.primaryGreen,
                  onChanged: (v) => setState(() => _focus = v),
                ),
                const Gap(20),
                _buildSettingRow(
                  icon: Icons.coffee_rounded,
                  label: 'Short Break',
                  value: _shortBreak,
                  unit: 'min',
                  min: 1,
                  max: 15,
                  color: const Color(0xFF3498DB),
                  onChanged: (v) => setState(() => _shortBreak = v),
                ),
                const Gap(20),
                _buildSettingRow(
                  icon: Icons.spa_rounded,
                  label: 'Long Break',
                  value: _longBreak,
                  unit: 'min',
                  min: 5,
                  max: 30,
                  color: const Color(0xFF9B59B6),
                  onChanged: (v) => setState(() => _longBreak = v),
                ),
                const Gap(20),
                _buildSettingRow(
                  icon: Icons.repeat_rounded,
                  label: 'Sessions until Long Break',
                  value: _sessions,
                  unit: '',
                  min: 2,
                  max: 6,
                  color: AppColors.warning,
                  onChanged: (v) => setState(() => _sessions = v),
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          // Actions
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: const Text('Cancel'),
                  ),
                ),
                const Gap(12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: () {
                      widget.onSave(_focus, _shortBreak, _longBreak, _sessions);
                      Navigator.pop(context);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryGreen,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Save Settings',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingRow({
    required IconData icon,
    required String label,
    required int value,
    required String unit,
    required int min,
    required int max,
    required Color color,
    required void Function(int) onChanged,
  }) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: color, size: 22),
        ),
        const Gap(16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Gap(4),
              SliderTheme(
                data: SliderThemeData(
                  activeTrackColor: color,
                  inactiveTrackColor: color.withValues(alpha: 0.2),
                  thumbColor: color,
                  overlayColor: color.withValues(alpha: 0.2),
                  trackHeight: 4,
                ),
                child: Slider(
                  value: value.toDouble(),
                  min: min.toDouble(),
                  max: max.toDouble(),
                  divisions: max - min,
                  onChanged: (v) => onChanged(v.round()),
                ),
              ),
            ],
          ),
        ),
        Container(
          width: 56,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.backgroundDark,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            unit.isNotEmpty ? '$value' : '$value',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
        ),
        if (unit.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(
              unit,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            ),
          ),
      ],
    );
  }
}
