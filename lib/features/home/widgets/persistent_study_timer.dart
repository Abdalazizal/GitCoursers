import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../../../core/storage/local_store.dart';
import '../../../core/learning/study_duration.dart' as core;

import '../../../core/errors/academy_error_text.dart';

/// Canonical duration is seconds. Legacy plan consumers can use rounded-up
/// minutes; the exact duration is never silently replaced by that estimate.
class StudyDuration {
  static int seconds(Map<String, dynamic> task) {
    final value = core.StudyDuration.seconds(task);
    if (value < 1 || value > 28800) {
      throw const FormatException('مدة المهمة غير صالحة');
    }
    return value;
  }

  static String label(Map<String, dynamic> task) =>
      core.StudyDuration.label(seconds(task));
}

/// A clock-based countdown: it survives closing the dialog, backgrounding the
/// app and process restarts by storing a deadline. It does NOT run a background
/// isolate or promise an OS notification while the app is closed.
class StudyTimerState {
  const StudyTimerState({required this.remainingSeconds, this.deadlineUtc});
  final int remainingSeconds;
  final DateTime? deadlineUtc;
  bool get running => deadlineUtc != null;

  int remainingAt(DateTime now) {
    if (deadlineUtc == null) return remainingSeconds;
    final delta = deadlineUtc!.difference(now.toUtc()).inMilliseconds;
    return delta <= 0 ? 0 : (delta + 999) ~/ 1000;
  }

  StudyTimerState pause(DateTime now) =>
      StudyTimerState(remainingSeconds: remainingAt(now));
  StudyTimerState start(DateTime now) => StudyTimerState(
      remainingSeconds: remainingAt(now),
      deadlineUtc: now.toUtc().add(Duration(seconds: remainingAt(now))));

  String encode() => jsonEncode({
        'remainingSeconds': remainingSeconds,
        'deadlineUtc': deadlineUtc?.toIso8601String(),
      });

  static StudyTimerState decode(String? raw, int fallback) {
    if (raw == null) return StudyTimerState(remainingSeconds: fallback);
    try {
      final data = jsonDecode(raw);
      if (data is! Map) throw const FormatException();
      final seconds = data['remainingSeconds'];
      final deadline = data['deadlineUtc'];
      if (seconds is! int || seconds < 0 || seconds > 28800) {
        throw const FormatException();
      }
      final date =
          deadline == null ? null : DateTime.tryParse(deadline.toString());
      if (deadline != null && date == null) throw const FormatException();
      return StudyTimerState(
          remainingSeconds: seconds, deadlineUtc: date?.toUtc());
    } catch (_) {
      return StudyTimerState(remainingSeconds: fallback);
    }
  }
}

class PersistentStudyTimerDialog extends StatefulWidget {
  const PersistentStudyTimerDialog(
      {super.key, required this.store, required this.task});
  final LocalStore store;
  final Map<String, dynamic> task;

  @override
  State<PersistentStudyTimerDialog> createState() =>
      _PersistentStudyTimerDialogState();
}

class _PersistentStudyTimerDialogState
    extends State<PersistentStudyTimerDialog> {
  Timer? _ticker;
  late StudyTimerState _clock;
  bool _busy = false;
  String? _error;

  String get _key => 'study_timer_v1:${widget.task['id']}';
  int get _initial => StudyDuration.seconds(widget.task);

  @override
  void initState() {
    super.initState();
    _clock = StudyTimerState.decode(widget.store.read(_key), _initial);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _save(StudyTimerState state) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.store.write(_key, state.encode());
      if (mounted) setState(() => _clock = state);
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'تعذر حفظ المؤقت: ${describeError(error)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final remaining = _clock.remainingAt(DateTime.now());
    final hh = (remaining ~/ 3600).toString().padLeft(2, '0');
    final mm = ((remaining ~/ 60) % 60).toString().padLeft(2, '0');
    final ss = (remaining % 60).toString().padLeft(2, '0');
    return AlertDialog(
      title: Text('مؤقت: ${widget.task['title'] ?? 'مهمة دراسية'}'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('$hh:$mm:$ss', style: Theme.of(context).textTheme.displaySmall),
        const SizedBox(height: 12),
        Text(_clock.running && remaining > 0
            ? 'يستمر احتساب الوقت بعد إغلاق النافذة أو التطبيق.'
            : remaining == 0
                ? 'انتهت المدة.'
                : 'المؤقت متوقف مؤقتًا.'),
        if (_error != null)
          Text(_error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ]),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('إغلاق')),
        TextButton(
            onPressed: _busy
                ? null
                : () => _save(StudyTimerState(remainingSeconds: _initial)),
            child: const Text('إعادة ضبط')),
        FilledButton.icon(
          onPressed: _busy || remaining == 0 && _clock.running
              ? null
              : () => _save(_clock.running
                  ? _clock.pause(DateTime.now())
                  : _clock.start(DateTime.now())),
          icon: Icon(_clock.running ? Icons.pause : Icons.play_arrow),
          label: Text(_clock.running ? 'إيقاف مؤقت' : 'بدء'),
        ),
      ],
    );
  }
}
