import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_tasks/lifeos_tasks.dart';

import '../app.dart';
import '../notifications/notification_service.dart';
import '../theme/theme_controller.dart';
import 'time_format.dart';
import 'time_providers.dart';

/// Fullscreen, distraction-free Pomodoro timer integrated with Tasks.
///
/// Uses [PomodoroEngine] for the focus/break state machine and persists each
/// focus block to [TimeRepository] with `isPomodoro: true`.
class PomodoroScreen extends ConsumerStatefulWidget {
  const PomodoroScreen({super.key, this.initialTask});

  final Task? initialTask;

  @override
  ConsumerState<PomodoroScreen> createState() => _PomodoroScreenState();
}

class _PomodoroScreenState extends ConsumerState<PomodoroScreen> {
  final PomodoroEngine _engine = PomodoroEngine();
  Timer? _ticker;
  Task? _selectedTask;
  String? _activeSessionId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selectedTask = widget.initialTask;
    _initTaskAndSession();
  }

  Future<void> _initTaskAndSession() async {
    final tasks = await ref.read(taskListProvider.future);
    final time = await ref.read(timeRepositoryProvider.future);
    final active = await time.activeSession();

    if (!mounted) return;
    setState(() {
      if (active != null) {
        _activeSessionId = active.id;
        _selectedTask ??= tasks.cast<Task?>().firstWhere(
              (t) => t?.id == active.taskId,
              orElse: () => null,
            );
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _startOrResume() async {
    if (_engine.isFinished) {
      _engine.reset();
    }
    if (_engine.state.phase == PomodoroPhase.focus &&
        _activeSessionId == null &&
        _selectedTask != null) {
      final time = await ref.read(timeRepositoryProvider.future);
      final session = await time.startSession(
        _selectedTask!.id,
        isPomodoro: true,
      );
      _activeSessionId = session.id;
      if (mounted) invalidateTime(ref);
    }

    _engine.start();
    _schedulePhaseNotification();
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    if (mounted) setState(() {});
  }

  void _pause() {
    _ticker?.cancel();
    _engine.pause();
    ref.read(notificationServiceProvider).cancelPomodoroAlert();
    setState(() {});
  }

  void _schedulePhaseNotification() {
    final st = _engine.state;
    if (!st.isRunning || st.phase == PomodoroPhase.finished) return;
    final title = st.phase == PomodoroPhase.focus
        ? 'Focus block complete'
        : 'Break over';
    final body = st.phase == PomodoroPhase.focus
        ? 'Great work! Time for a ${st.round % _engine.config.longBreakEvery == 0 ? 'long' : 'short'} break.'
        : 'Ready for your next focus round.';
    ref.read(notificationServiceProvider).schedulePomodoroAlert(
          delay: st.remaining,
          title: title,
          body: body,
        );
  }

  Future<void> _onTick() async {
    final prevPhase = _engine.state.phase;
    final nextState = _engine.tick();

    // When a focus block completes and transitions into a break/finished,
    // close the recorded TimeSession so the focus minutes are persisted.
    if (prevPhase != nextState.phase) {
      unawaited(HapticFeedback.heavyImpact());
      unawaited(SystemSound.play(SystemSoundType.alert));
      _schedulePhaseNotification();
    }
    if (prevPhase == PomodoroPhase.focus &&
        nextState.phase != PomodoroPhase.focus) {
      await _stopActiveSession();
    }

    // If a break finishes and starts the next focus round, open a new session.
    if (prevPhase.isBreak &&
        nextState.phase == PomodoroPhase.focus &&
        nextState.isRunning &&
        _selectedTask != null &&
        _activeSessionId == null) {
      final time = await ref.read(timeRepositoryProvider.future);
      final session = await time.startSession(
        _selectedTask!.id,
        isPomodoro: true,
      );
      _activeSessionId = session.id;
      if (mounted) invalidateTime(ref);
    }

    if (nextState.phase == PomodoroPhase.finished) {
      _ticker?.cancel();
    }

    if (mounted) setState(() {});
  }

  Future<void> _skipPhase() async {
    final prevPhase = _engine.state.phase;
    if (prevPhase == PomodoroPhase.focus) {
      await _stopActiveSession();
    }
    _engine.skip();
    if (!_engine.state.isRunning) {
      _ticker?.cancel();
    }
    if (mounted) setState(() {});
  }

  Future<void> _reset() async {
    _ticker?.cancel();
    await ref.read(notificationServiceProvider).cancelPomodoroAlert();
    await _stopActiveSession();
    _engine.reset();
    if (mounted) setState(() {});
  }

  Future<void> _finishAndClose() async {
    if (_saving) return;
    setState(() => _saving = true);
    _ticker?.cancel();
    _engine.pause();
    await ref.read(notificationServiceProvider).cancelPomodoroAlert();
    await _stopActiveSession();
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _stopActiveSession() async {
    final id = _activeSessionId;
    if (id == null) return;
    _activeSessionId = null;
    final time = await ref.read(timeRepositoryProvider.future);
    await time.stopSession(id);
    if (mounted) invalidateTime(ref);
  }

  Future<void> _pickTask() async {
    final tasks = await ref.read(taskListProvider.future);
    final openTasks = tasks.where((t) => !t.isCompleted).toList();
    final candidates = openTasks.isNotEmpty ? openTasks : tasks;
    if (!mounted) return;

    final picked = await showModalBottomSheet<({Task? task})>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return ListView.builder(
          shrinkWrap: true,
          itemCount: candidates.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              final selected = _selectedTask == null;
              return ListTile(
                key: const Key('pomo-no-task-option'),
                leading: Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked,
                  color: selected ? LifeOSPalette.teal : null,
                ),
                title: const Text('Free Focus (No task)'),
                subtitle: const Text('Run the timer without linking a task'),
                onTap: () => Navigator.pop(ctx, (task: null)),
              );
            }
            final t = candidates[index - 1];
            final selected = t.id == _selectedTask?.id;
            return ListTile(
              leading: Icon(
                selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                color: selected ? LifeOSPalette.teal : null,
              ),
              title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: t.category != null ? Text(t.category!) : null,
              onTap: () => Navigator.pop(ctx, (task: t)),
            );
          },
        );
      },
    );

    if (picked != null && picked.task?.id != _selectedTask?.id) {
      if (_activeSessionId != null) {
        await _stopActiveSession();
      }
      if (mounted) {
        setState(() => _selectedTask = picked.task);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _engine.state;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = switch (state.phase) {
      PomodoroPhase.focus => LifeOSPalette.teal,
      PomodoroPhase.shortBreak || PomodoroPhase.longBreak => LifeOSPalette.sage,
      PomodoroPhase.finished => LifeOSPalette.sand,
    };

    return PopScope(
      canPop: _activeSessionId == null && !state.isRunning,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop) {
          await _finishAndClose();
        }
      },
      child: Scaffold(
        backgroundColor: isDark ? const Color(0xFF070B12) : const Color(0xFFF6F9FC),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            key: const Key('pomo-close-btn'),
            tooltip: 'Close',
            icon: const Icon(Icons.close_rounded),
            onPressed: _finishAndClose,
          ),
          title: Text(
            'Round ${state.round} of ${_engine.config.longBreakEvery}',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          centerTitle: true,
          actions: [
            if (_selectedTask != null && !_selectedTask!.isCompleted)
              IconButton(
                key: const Key('pomo-complete-task-btn'),
                tooltip: 'Mark task done',
                icon: const Icon(Icons.check_circle_outline_rounded),
                onPressed: () async {
                  final task = _selectedTask!;
                  final repo = await ref.read(taskRepositoryProvider.future);
                  if (!task.isCompleted) {
                    await repo.toggle(task.id);
                  }
                  ref.invalidate(taskListProvider);
                  await _finishAndClose();
                },
              ),
            TextButton(
              key: const Key('pomo-finish-btn'),
              onPressed: _finishAndClose,
              child: const Text('Done'),
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Column(
              children: [
                // Task selector pill
                InkWell(
                  key: const Key('pomo-task-picker'),
                  onTap: _pickTask,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: isDark
                          ? LifeOSPalette.surfaceCard
                          : Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: accent.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.task_alt_rounded, size: 18, color: accent),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _selectedTask?.title ?? 'Free Focus (No task)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(Icons.expand_more_rounded, size: 18),
                      ],
                    ),
                  ),
                ),

                const Spacer(),

                // Phase badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    state.phase.label.toUpperCase(),
                    key: const Key('pomo-phase-label'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.4,
                      color: accent,
                    ),
                  ),
                ),

                const SizedBox(height: 28),

                // Circular countdown ring
                SizedBox(
                  width: 250,
                  height: 250,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 250,
                        height: 250,
                        child: CircularProgressIndicator(
                          value: 1.0 - state.progress(_engine.currentPhaseDuration),
                          strokeWidth: 10,
                          backgroundColor: accent.withValues(alpha: 0.15),
                          valueColor: AlwaysStoppedAnimation<Color>(accent),
                          strokeCap: StrokeCap.round,
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            formatClock(state.remaining),
                            key: const Key('pomo-countdown'),
                            style: TextStyle(
                              fontSize: 52,
                              fontWeight: FontWeight.w800,
                              fontFeatures: const [FontFeature.tabularFigures()],
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            state.isRunning
                                ? 'Stay focused'
                                : (state.phase == PomodoroPhase.finished
                                    ? 'Session complete'
                                    : 'Paused'),
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const Spacer(),

                // Controls
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton.filledTonal(
                      key: const Key('pomo-reset-btn'),
                      tooltip: 'Reset',
                      onPressed: _reset,
                      iconSize: 26,
                      padding: const EdgeInsets.all(14),
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                    const SizedBox(width: 20),
                    FilledButton.icon(
                      key: const Key('pomo-play-pause-btn'),
                      onPressed: state.isRunning ? _pause : _startOrResume,
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 32,
                          vertical: 18,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(32),
                        ),
                      ),
                      icon: Icon(
                        state.isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        size: 28,
                      ),
                      label: Text(
                        state.isRunning
                            ? 'Pause'
                            : (state.phase == PomodoroPhase.finished ? 'Restart' : 'Start'),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 20),
                    IconButton.filledTonal(
                      key: const Key('pomo-skip-btn'),
                      tooltip: 'Skip phase',
                      onPressed: _skipPhase,
                      iconSize: 26,
                      padding: const EdgeInsets.all(14),
                      icon: const Icon(Icons.skip_next_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
