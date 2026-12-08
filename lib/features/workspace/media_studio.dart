import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/academy_select_field.dart';
import 'dart:async';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/academy/media_viewing_history.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/reference_design_shell.dart';
import '../../app/widgets/dashboard_visual_scope.dart';
import '../../app/widgets/premium_stat_grid.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import '../../core/content/wav_audio_processor.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'media_source_stub.dart' if (dart.library.html) 'media_source_web.dart'
    as media_source;
import '../../core/content/media_transcript.dart';
import '../../core/content/lecture_learning_builder.dart';
import '../../core/content/lecture_review_builder.dart';
import '../../core/storage/local_store.dart';
import '../../core/home/home_resume.dart';

import '../../core/errors/academy_error_text.dart';

/// Local-first media catalog and manual transcript editor.
/// Does not claim to enhance, transcribe, or persist media binaries.
class MediaStudio extends StatefulWidget {
  const MediaStudio(
      {super.key,
      required this.store,
      this.initialProjectId,
      this.initialSeekSeconds});
  final LocalStore store;
  final String? initialProjectId;
  final int? initialSeekSeconds;
  @override
  State<MediaStudio> createState() => _MediaStudioState();
}

class _MediaStudioState extends State<MediaStudio> with WidgetsBindingObserver {
  static const key = 'stage3_media_projects';
  final title = TextEditingController();
  final notes = TextEditingController();
  final start = TextEditingController(text: '0');
  final end = TextEditingController(text: '10');
  final spoken = TextEditingController();
  late List<Map<String, dynamic>> projects;
  String? selectedId;
  String? _projectsRaw;
  String? sourceName;
  int? sourceBytes;
  List<TranscriptCue> cues = [];
  bool unreadable = false;
  bool busy = false;
  VideoPlayerController? player;
  String? playbackError;
  double speed = 1.0;
  bool loadingMedia = false;
  bool processingAudio = false;
  String? audioReport;

  // Media bytes are never copied into Hive. Only bounded, sampled playback
  // intervals from a matching, saved project can enter the local journal.
  Timer? _watchTimer;
  int? _samplePositionMs;
  DateTime? _sampleAt;
  bool _wasPlaying = false;
  int _pendingWatchedMs = 0;
  bool _watchSaveBusy = false;
  Future<void> _watchTail = Future<void>.value();
  bool _watchSaveFailed = false;
  // An asynchronous watch-journal flush cannot run in PopScope.canPop.
  // The first back request is intercepted; after successful persistence the
  // route is approved and popped exactly once on the following frame.
  bool _exitApproved = false;
  bool _exitCheckRunning = false;

  bool get _canTrack {
    if (selectedId == null ||
        sourceName == null ||
        sourceBytes == null ||
        sourceBytes! <= 0 ||
        player?.value.isInitialized != true) {
      return false;
    }
    return projects.any((row) =>
        row['id'] == selectedId &&
        row['sourceName'] == sourceName &&
        row['sourceBytes'] == sourceBytes);
  }

  void _resetSample() {
    _sampleAt = null;
    _samplePositionMs = null;
    _wasPlaying = false;
  }

  void _sampleWatch() {
    final current = player;
    if (!_canTrack || current == null) {
      _resetSample();
      return;
    }
    final value = current.value;
    final now = DateTime.now().toUtc();
    final position = value.position.inMilliseconds;
    if (_sampleAt != null && _samplePositionMs != null) {
      _pendingWatchedMs += MediaViewingHistory.eligibleWatchedMs(
        beforePositionMs: _samplePositionMs!,
        afterPositionMs: position,
        elapsedMs: now.difference(_sampleAt!).inMilliseconds,
        speed: value.playbackSpeed,
        continuouslyPlaying:
            _wasPlaying && value.isPlaying && !value.isBuffering,
      );
    }
    _sampleAt = now;
    _samplePositionMs = position;
    _wasPlaying = value.isPlaying && !value.isBuffering;
    if (_pendingWatchedMs >= 8000 && !_watchSaveBusy) {
      unawaited(_flushWatch());
    }
  }

  Future<void> _flushWatch({bool includePosition = false}) {
    final previous = _watchTail;
    final completed = Completer<void>();
    _watchTail = completed.future;
    return () async {
      await previous;
      try {
        await _commitWatch(includePosition: includePosition);
      } finally {
        completed.complete();
      }
    }();
  }

  Future<void> _commitWatch({bool includePosition = false}) async {
    if (!_canTrack) return;
    final current = player!;
    final delta =
        _pendingWatchedMs.clamp(0, MediaViewingHistory.maxIncrementMs).toInt();
    if (delta == 0 && !includePosition) return;
    final projectId = selectedId!;
    final fileName = sourceName!;
    final size = sourceBytes!;
    final project = projects.firstWhere((p) => p['id'] == projectId);
    final displayTitle = project['title']?.toString() ?? 'محاضرة';
    final durationMs = current.value.duration.inMilliseconds;
    final positionMs =
        current.value.position.inMilliseconds.clamp(0, durationMs).toInt();
    if (durationMs <= 0) return;
    _watchSaveBusy = true;
    _pendingWatchedMs -= delta;
    try {
      final expected = widget.store.read(MediaViewingHistory.key);
      final old = widget.store.readRecords(MediaViewingHistory.key);
      final next = MediaViewingHistory.record(old,
          projectId: projectId,
          title: displayTitle,
          sourceName: fileName,
          sourceBytes: size,
          positionMs: positionMs,
          durationMs: durationMs,
          watchedDeltaMs: delta);
      await widget.store.writeRecordsBatch({MediaViewingHistory.key: next},
          expectedRaw: {MediaViewingHistory.key: expected});
      _watchSaveFailed = false;
    } catch (e) {
      // A failure never marks uncommitted time as saved. Keep the pending
      // increment only while the same media/project is still selected.
      if (selectedId == projectId &&
          sourceName == fileName &&
          sourceBytes == size) {
        _pendingWatchedMs += delta;
      }
      if (!_watchSaveFailed) {
        message('لم يُحفظ سجل المشاهدة؛ تحقق من التخزين: ${describeError(e)}');
      }
      _watchSaveFailed = true;
    } finally {
      _watchSaveBusy = false;
    }
  }

  Future<void> _releasePlayback() async {
    _sampleWatch();
    await _flushWatch(includePosition: true);
    if (_pendingWatchedMs > 0) {
      throw StateError('سجل مشاهدة غير محفوظ؛ أعد المحاولة قبل تغيير المحاضرة');
    }
    _resetSample();
    final previous = player;
    player = null;
    if (previous != null) {
      await previous.pause();
      await previous.dispose();
      media_source.releaseMediaSource(previous);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _watchTimer =
        Timer.periodic(const Duration(seconds: 1), (_) => _sampleWatch());
    try {
      _projectsRaw = widget.store.read(key);
      projects = widget.store.readRecords(key);
    } catch (_) {
      projects = [];
      unreadable = true;
    }
    if (!unreadable && widget.initialProjectId != null) {
      final candidates =
          projects.where((row) => row['id'] == widget.initialProjectId);
      if (candidates.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) openProject(candidates.first);
        });
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _watchTimer?.cancel();
    _sampleWatch();
    // Last local checkpoint is attempted before the controllers are released.
    // OS termination may still interrupt a write; periodic writes limit loss.
    unawaited(_flushWatch(includePosition: true));
    title.dispose();
    notes.dispose();
    start.dispose();
    end.dispose();
    spoken.dispose();
    final previous = player;
    player = null;
    previous?.dispose();
    media_source.releaseMediaSource(previous);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      // A background transition is not evidence of continued viewing.
      _sampleWatch();
      unawaited(() async {
        try {
          await player?.pause();
          await _flushWatch(includePosition: true);
        } catch (e) {
          message(
              'تعذر حفظ تقدم المشاهدة عند تعليق التطبيق: ${describeError(e)}');
        } finally {
          _resetSample();
        }
      }());
    }
  }

  void message(String value) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(value)));
    }
  }

  Future<void> pickMedia() async {
    if (loadingMedia) return;
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const [
          'mp3',
          'wav',
          'm4a',
          'mp4',
          'mov',
          'webm',
          'ogg'
        ],
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;
      final file = picked.files.single;
      final expectedFile = sourceName;
      if (file.size > 150 * 1024 * 1024) {
        message(
            'حجم الملف يتجاوز 150 ميجابايت. استخدم ملفاً أصغر للمعاينة المحلية.');
        return;
      }
      _sampleWatch();
      await _flushWatch(includePosition: true);
      if (_pendingWatchedMs > 0) {
        message('تعذر حفظ المشاهدة السابقة؛ لم يتغير مصدر الفيديو.');
        return;
      }
      _resetSample();
      setState(() {
        loadingMedia = true;
        playbackError = null;
      });
      VideoPlayerController? next;
      try {
        next = await media_source.createMediaController(file);
        await next.initialize();
        await next.setPlaybackSpeed(speed);
        // A saved lecture position can be restored only after the user
        // reselects the matching local media file; its bytes are not stored.
        var restoredLecturePoint = false;
        if (widget.initialProjectId == selectedId &&
            widget.initialSeekSeconds != null &&
            widget.initialSeekSeconds! > 0 &&
            expectedFile != null &&
            expectedFile == file.name) {
          final requested = Duration(seconds: widget.initialSeekSeconds!);
          final duration = next.value.duration;
          await next.seekTo(requested > duration ? duration : requested);
          restoredLecturePoint = true;
        }
        // Without a lecture point, resume from this learner's saved viewing position.
        // Best effort: an unreadable history starts from the beginning.
        if (!restoredLecturePoint && selectedId != null) {
          try {
            final resumeMs = MediaViewingHistory.resumePositionMs(
                widget.store.readRecords(MediaViewingHistory.key),
                projectId: selectedId!,
                sourceName: file.name,
                sourceBytes: file.size);
            if (resumeMs > 0) {
              final duration = next.value.duration;
              final target = Duration(milliseconds: resumeMs);
              await next.seekTo(target > duration ? duration : target);
            }
          } catch (_) {}
        }
        if (!mounted) {
          await next.dispose();
          media_source.releaseMediaSource(next);
          return;
        }
        final previous = player;
        setState(() {
          player = next;
          sourceName = file.name;
          sourceBytes = file.size;
        });
        await previous?.dispose();
        media_source.releaseMediaSource(previous);
        message('الملف جاهز للمعاينة. لا تُحفظ بيانات الوسائط؛ '
            '${expectedFile == file.name && widget.initialSeekSeconds != null ? 'طُبقت نقطة التوقف عند توفرها.' : 'يجب اختيار الملف المرجعي المطابق لاستعادة موضعه.'}');
      } catch (e) {
        if (next != null) {
          await next.dispose();
          media_source.releaseMediaSource(next);
        }
        if (mounted) setState(() => playbackError = describeError(e));
        message('تعذر تشغيل الوسائط: ${describeError(e)}');
      } finally {
        if (mounted) setState(() => loadingMedia = false);
      }
    } catch (e) {
      message('تعذر اختيار الملف: ${describeError(e)}');
    }
  }

  Future<void> enhanceWav() async {
    if (processingAudio) return;
    try {
      final picked = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['wav'],
          withData: true);
      if (picked == null || picked.files.isEmpty) return;
      final file = picked.files.single;
      final data = file.bytes;
      if (data == null) {
        message('تعذر قراءة الملف. اختر ملف WAV محلياً.');
        return;
      }
      setState(() {
        processingAudio = true;
        audioReport = null;
      });
      // Processing is bounded to 30 MB; compute runs outside the UI isolate.
      final result = await compute(_processWavInBackground, data);
      if (!mounted) return;
      final name =
          file.name.replaceAll(RegExp(r'\.wav$', caseSensitive: false), '');
      final destination = await FilePicker.platform.saveFile(
        dialogTitle: 'حفظ النسخة الصوتية المحسنة',
        fileName: '${name}_enhanced.wav',
        type: FileType.custom,
        allowedExtensions: const ['wav'],
        bytes: result.bytes,
      );
      if (!mounted) return;
      setState(() => audioReport =
          'المدة: ${result.durationSeconds.toStringAsFixed(1)} ثانية • '
              'معامل رفع المستوى: ${result.appliedGain.toStringAsFixed(2)}× • '
              'عينات منخفضة المستوى خُفّضت: ${result.attenuatedSamples}. '
              '${destination == null ? 'لم يتم تأكيد الحفظ.' : 'تم إرسال الملف للحفظ.'}');
      if (destination != null) {
        message('اكتملت معالجة WAV. قارن النسخة الناتجة بالأصل قبل اعتمادها.');
      }
    } catch (e) {
      message('تعذرت معالجة WAV: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => processingAudio = false);
    }
  }

  Future<void> savePlaybackPosition() async {
    final current = player;
    if (current == null ||
        !current.value.isInitialized ||
        selectedId == null ||
        current.value.duration.inSeconds < 1) {
      message('احفظ مشروع المحاضرة وحدد ملف وسائط صالحاً أولاً.');
      return;
    }
    try {
      _sampleWatch();
      await _flushWatch(includePosition: true);
      final existingRaw = widget.store.read(HomeResume.key);
      final existing = widget.store.readRecords(HomeResume.key);
      if (HomeResume.validate(existing).isNotEmpty) {
        throw const FormatException('سجل نقاط التوقف غير صالح، لم يُستبدل');
      }
      final total = current.value.duration.inSeconds;
      final position = current.value.position.inSeconds.clamp(0, total).toInt();
      final updated = HomeResume.upsert(existing,
          kind: 'lecture',
          contentId: selectedId!,
          title: title.text.trim().isEmpty ? 'محاضرة' : title.text.trim(),
          position: position,
          total: total,
          now: DateTime.now());
      await widget.store.writeRecordsBatch({HomeResume.key: updated},
          expectedRaw: {HomeResume.key: existingRaw});
      message(
          'حُفظ موضع التشغيل ($position ثانية). اختر الملف نفسه عند الاستئناف.');
    } catch (e) {
      message('تعذر حفظ نقطة المحاضرة: ${describeError(e)}');
    }
  }

  Future<void> seekTo(int milliseconds) async {
    final current = player;
    if (current == null || !current.value.isInitialized) {
      message('اختر ملف الوسائط أولاً');
      return;
    }
    _sampleWatch();
    await _flushWatch(includePosition: true);
    if (_pendingWatchedMs > 0) {
      message('تعذر حفظ مقطع المشاهدة السابق؛ أعد المحاولة قبل الانتقال.');
      return;
    }
    _resetSample(); // Scrubbing forward must not count as watching.
    final duration = current.value.duration;
    final requested = Duration(milliseconds: milliseconds);
    await current.seekTo(requested > duration ? duration : requested);
  }

  Widget playbackPanel() {
    final current = player;
    if (current == null || !current.value.isInitialized) {
      return HorizonPanel(
          padding: EdgeInsets.zero,
          child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(playbackError ??
                  'اختر ملفاً لتشغيله محلياً. عند إعادة فتح المشروع يجب اختيار الملف مجدداً.')));
    }
    return HorizonPanel(
        padding: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: AnimatedBuilder(
              animation: current,
              builder: (context, _) {
                final state = current.value;
                final durationMs = state.duration.inMilliseconds;
                final positionMs =
                    state.position.inMilliseconds.clamp(0, durationMs);
                return Column(children: [
                  if (state.size.width > 0 && state.size.height > 0)
                    ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 300),
                        child: AspectRatio(
                            aspectRatio: state.aspectRatio,
                            child: VideoPlayer(current))),
                  Slider(
                      value: durationMs == 0 ? 0 : positionMs.toDouble(),
                      max: durationMs <= 0 ? 1 : durationMs.toDouble(),
                      onChanged: durationMs == 0
                          ? null
                          : (value) => seekTo(value.round())),
                  Text(
                      '${MediaTranscript.timestamp(positionMs)} / ${MediaTranscript.timestamp(durationMs)}'),
                  Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
                    IconButton(
                        tooltip: 'رجوع 10 ثوان',
                        icon: const Icon(Icons.replay_10),
                        onPressed: () =>
                            seekTo((positionMs - 10000).clamp(0, durationMs))),
                    IconButton(
                        tooltip: state.isPlaying ? 'إيقاف مؤقت' : 'تشغيل',
                        icon: Icon(state.isPlaying
                            ? Icons.pause_circle
                            : Icons.play_circle),
                        onPressed: () async {
                          _sampleWatch();
                          if (state.isPlaying) {
                            await current.pause();
                            await _flushWatch(includePosition: true);
                            _resetSample();
                          } else {
                            _resetSample();
                            await current.play();
                          }
                        }),
                    IconButton(
                        tooltip: 'تقديم 10 ثوان',
                        icon: const Icon(Icons.forward_10),
                        onPressed: () =>
                            seekTo((positionMs + 10000).clamp(0, durationMs))),
                    IconButton(
                        tooltip: 'حفظ موضع تشغيل المحاضرة',
                        icon: const Icon(Icons.bookmark_add_outlined),
                        onPressed:
                            selectedId == null ? null : savePlaybackPosition),
                    SizedBox(
                        width: 154,
                        child: AcademySelectField<double>(
                            label: 'سرعة التشغيل',
                            icon: Icons.speed,
                            value: speed,
                            options: {
                              for (final v in const [
                                0.5,
                                0.75,
                                1.0,
                                1.25,
                                1.5,
                                2.0
                              ])
                                v: '${v}x'
                            },
                            onChanged: (v) async {
                              if (v == null) return;
                              _sampleWatch();
                              await _flushWatch(includePosition: true);
                              _resetSample();
                              await current.setPlaybackSpeed(v);
                              if (mounted) setState(() => speed = v);
                            })),
                  ]),
                ]);
              }),
        ));
  }

  void addCue() {
    final s = MediaTranscript.parseSeconds(start.text);
    final e = MediaTranscript.parseSeconds(end.text);
    if (s == null || e == null || e <= s || spoken.text.trim().isEmpty) {
      message('أدخل بداية ونهاية صحيحتين بالثواني ونصاً غير فارغ');
      return;
    }
    final candidate = [...cues, TranscriptCue(s, e, spoken.text.trim())]
      ..sort((a, b) => a.startMs.compareTo(b.startMs));
    final errors = MediaTranscript.validate(candidate);
    if (errors.isNotEmpty) {
      message(errors.first);
      return;
    }
    setState(() {
      cues = candidate;
      start.text = (e / 1000).toString();
      end.text = (e / 1000 + 10).toString();
      spoken.clear();
    });
  }

  Future<void> save() async {
    if (unreadable || busy) {
      message(
          'لا يمكن الكتابة: البيانات القديمة غير قابلة للقراءة أو الحفظ جارٍ');
      return;
    }
    if (title.text.trim().isEmpty) {
      message('أدخل عنوان المحاضرة');
      return;
    }
    final errors = MediaTranscript.validate(cues);
    if (errors.isNotEmpty) {
      message(errors.first);
      return;
    }
    setState(() => busy = true);
    final id = selectedId ?? DateTime.now().microsecondsSinceEpoch.toString();
    final record = <String, dynamic>{
      'id': id,
      'title': title.text.trim(),
      'notes': notes.text,
      'sourceName': sourceName ?? '',
      'sourceBytes': sourceBytes ?? 0,
      'cues': cues.map((e) => e.toJson()).toList(),
      'updatedAt': DateTime.now().toIso8601String(),
      'processingMethod': 'manual_transcript_v1',
    };
    final next = projects.map((e) => Map<String, dynamic>.from(e)).toList();
    final index = next.indexWhere((e) => e['id'] == id);
    if (index < 0) {
      next.insert(0, record);
    } else {
      next[index] = record;
    }
    try {
      await widget.store
          .writeRecordsBatch({key: next}, expectedRaw: {key: _projectsRaw});
      if (!mounted) return;
      _projectsRaw = widget.store.read(key);
      setState(() {
        projects = next;
        selectedId = id;
      });
      message('تم حفظ مشروع المحاضرة محلياً');
    } catch (e) {
      message('فشل الحفظ: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> openProject(Map<String, dynamic> project) async {
    try {
      await _releasePlayback();
    } catch (e) {
      message('لم نغيّر المحاضرة: ${describeError(e)}');
      return;
    }
    if (!mounted) return;
    try {
      final parsed = (project['cues'] as List)
          .map((e) =>
              TranscriptCue.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      setState(() {
        selectedId = project['id'] as String;
        title.text = project['title']?.toString() ?? '';
        notes.text = project['notes']?.toString() ?? '';
        sourceName = project['sourceName']?.toString();
        sourceBytes = (project['sourceBytes'] as num?)?.toInt();
        cues = parsed;
      });
    } catch (e) {
      message('سجل غير صالح: ${describeError(e)}');
    }
  }

  Future<void> newProject() async {
    try {
      await _releasePlayback();
    } catch (e) {
      message('لم ننشئ مشروعًا جديدًا: ${describeError(e)}');
      return;
    }
    if (!mounted) return;
    setState(() {
      selectedId = null;
      title.clear();
      notes.clear();
      spoken.clear();
      sourceName = null;
      sourceBytes = null;
      cues = [];
    });
  }

  Future<void> deleteProject() async {
    if (selectedId == null || unreadable || busy) return;
    final approved = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('حذف مشروع المحاضرة؟'),
                content: const Text(
                    'سيُحذف النص والملاحظات المحفوظة محلياً. لن يُحذف ملف الوسائط الأصلي.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('حذف'))
                ]));
    if (approved != true) return;
    try {
      await _releasePlayback();
    } catch (e) {
      message('لم نحذف مشروع المحاضرة: ${describeError(e)}');
      return;
    }
    final next = projects.where((p) => p['id'] != selectedId).toList();
    try {
      await widget.store
          .writeRecordsBatch({key: next}, expectedRaw: {key: _projectsRaw});
      if (!mounted) return;
      _projectsRaw = widget.store.read(key);
      setState(() => projects = next);
      await newProject();
      message('حُذف المشروع');
    } catch (e) {
      message('تعذر الحذف: ${describeError(e)}');
    }
  }

  void previewSrt() {
    try {
      final srt = MediaTranscript.toSrt(cues);
      horizonShowDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('معاينة الترجمة SRT'),
                  content: SizedBox(
                      width: 650,
                      height: 380,
                      child: SingleChildScrollView(
                          child: SelectableText(
                              srt.isEmpty ? 'أضف مقاطع نصية أولاً' : srt))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق'))
                  ]));
    } catch (e) {
      message('تعذر إنشاء المعاينة: ${describeError(e)}');
    }
  }

  Future<void> publishReviewDrafts() async {
    if (busy || unreadable) return;
    if (title.text.trim().isEmpty) {
      message('أدخل عنوان المحاضرة أولاً');
      return;
    }
    try {
      final drafts = LectureReviewBuilder.drafts(cues);
      // Every draft is editable. Answers quote the transcript, not verified facts.
      final edited = <Map<String, String>>[];
      for (final draft in drafts) {
        if (!mounted) return;
        final question = TextEditingController(text: draft.question);
        final answer = TextEditingController(text: draft.answer);
        try {
          final result = await horizonShowDialog<Map<String, String>>(
              context: context,
              builder: (ctx) => DiscardChangesGuard(
                  controllers: [question, answer],
                  child: AlertDialog(
                    title: Text(
                        'مراجعة بطاقة ${edited.length + 1} من ${drafts.length}'),
                    content: SizedBox(
                        width: 560,
                        child: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                              const Text(
                                  'الإجابة اقتباس من التفريغ اليدوي؛ تحقق منها قبل اعتمادها.'),
                              TextField(
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.long)
                                  ],
                                  controller: question,
                                  maxLines: 2,
                                  decoration: const InputDecoration(
                                      labelText: 'السؤال')),
                              TextField(
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.long)
                                  ],
                                  controller: answer,
                                  maxLines: 5,
                                  decoration: const InputDecoration(
                                      labelText: 'الإجابة')),
                            ]))),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إلغاء العملية')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, {
                                'question': question.text.trim(),
                                'answer': answer.text.trim()
                              }),
                          child: const Text('التالي')),
                    ],
                  )));
          if (result == null) return;
          if (result['question']!.isEmpty || result['answer']!.isEmpty) {
            message('السؤال والإجابة مطلوبان');
            return;
          }
          edited.add(result);
        } finally {
          question.dispose();
          answer.dispose();
        }
      }
      if (!mounted || edited.isEmpty) return;
      final kind = await horizonShowDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
                title: const Text('حفظ مواد المراجعة'),
                content: Text(
                    'تمت مراجعة ${edited.length} عناصر. اختر الوجهة. ستبقى مرتبطة بمصدر المحاضرة.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إلغاء')),
                  OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, 'stage3_questions'),
                      child: const Text('بنك الأسئلة')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, 'stage3_cards'),
                      child: const Text('بطاقات المراجعة')),
                ],
              ));
      if (kind == null || !mounted) return;
      setState(() => busy = true);
      final existing = widget.store.readRecords(kind);
      final now = DateTime.now();
      final records = <Map<String, dynamic>>[];
      for (var i = 0; i < edited.length; i++) {
        final draft = drafts[i];
        records.add({
          'id': '${now.microsecondsSinceEpoch}_$i',
          'title': edited[i]['question'],
          'field0': edited[i]['question'],
          'field1': edited[i]['answer'],
          'field2': title.text.trim(),
          'field3': kind == 'stage3_questions'
              ? 'اقتباس من التفريغ اليدوي؛ يحتاج إلى تحقق'
              : 'محاضرة',
          'sourceMediaProjectId': selectedId ?? '',
          'sourceMediaName': sourceName ?? '',
          'sourceStartMs': draft.startMs,
          'sourceEndMs': draft.endMs,
          'processingMethod': 'manual_transcript_review_v1',
          'reviewRequired': true,
          'updatedAt': now.toIso8601String(),
        });
      }
      await widget.store.writeRecords(kind, [...records, ...existing]);
      message(
          'تم حفظ ${records.length} عناصر محلياً. راجع صحة الإجابات قبل النشر.');
    } catch (e) {
      message('تعذر إنشاء مواد المراجعة: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> publishLearningMaterial() async {
    if (busy || unreadable) return;
    if (title.text.trim().isEmpty || cues.isEmpty) {
      message('أدخل عنوان المحاضرة ومقاطع التفريغ أولاً');
      return;
    }
    try {
      final lesson = LectureLearningBuilder.lesson(title.text, cues);
      final choice = await horizonShowDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
                title: const Text('تحويل المحاضرة إلى مادة تعليمية'),
                content: SizedBox(
                    width: 650,
                    height: 420,
                    child: Column(children: [
                      const Text(
                          'معاينة قبل الحفظ: النص مستخرج من التفريغ اليدوي فقط؛ لا تُولّد إجابات أو حقائق جديدة.'),
                      const SizedBox(height: 8),
                      Expanded(
                          child: SingleChildScrollView(
                              child: SelectableText(lesson))),
                    ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إلغاء')),
                  OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, 'note'),
                      child: const Text('حفظ كملخص')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, 'lesson'),
                      child: const Text('حفظ كدرس')),
                ],
              ));
      if (choice == null || !mounted) return;
      final collection =
          choice == 'lesson' ? 'stage3_interactive_lessons' : 'stage3_notes';
      final existing = widget.store.readRecords(collection);
      final id = DateTime.now().microsecondsSinceEpoch.toString();
      final record = <String, dynamic>{
        'id': id,
        'title': title.text.trim(),
        'field0': title.text.trim(),
        'field1': choice == 'lesson'
            ? lesson
            : LectureLearningBuilder.transcript(cues),
        'field2': 'محاضرة',
        'field3': sourceName ?? '',
        'sourceMediaProjectId': selectedId ?? '',
        'sourceMediaName': sourceName ?? '',
        'processingMethod': 'manual_transcript_to_learning_v1',
        'reviewRequired': true,
        'updatedAt': DateTime.now().toIso8601String(),
      };
      setState(() => busy = true);
      await widget.store.writeRecords(collection, [record, ...existing]);
      if (mounted) {
        message(
            'تم إنشاء ${choice == 'lesson' ? 'الدرس' : 'الملخص'} محلياً. راجعه قبل النشر.');
      }
    } catch (e) {
      message(
          'تعذر إنشاء المادة: ${describeError(e)}. لم تُستبدل البيانات السابقة.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> _beforeLeaving() async {
    _sampleWatch();
    await _flushWatch(includePosition: true);
    if (_pendingWatchedMs > 0) {
      message('لم تُحفظ ثواني المشاهدة الأخيرة؛ حاول الحفظ قبل مغادرة الصفحة.');
      return false;
    }
    return true;
  }

  Future<void> _handleBackRequest() async {
    if (_exitApproved || _exitCheckRunning || !mounted) return;
    _exitCheckRunning = true;
    try {
      final safeToLeave = await _beforeLeaving();
      if (!safeToLeave || !mounted) return;
      setState(() => _exitApproved = true);
      // PopScope updates its canPop registration during the next build.
      // Popping earlier would be rejected and could trap the user on this page.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop();
      });
    } catch (error) {
      // Never bypass the journal guard when a storage write fails.
      if (mounted) {
        message('تعذر حفظ تقدم المشاهدة قبل الخروج: ${describeError(error)}');
      }
    } finally {
      _exitCheckRunning = false;
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<void>(
      canPop: _exitApproved,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_handleBackRequest());
      },
      child: Scaffold(
        appBar: AcademyAppBar(
            title: const Text('قاعة التعلم · استوديو الوسائط'),
            bottom: const HorizonAppBarAccent()),
        body: HorizonListView
            .children(padding: const EdgeInsets.all(16), children: [
          DashboardVisualScope(
              store: widget.store,
              scope: 'learning',
              title: 'تخصيص مؤشرات قاعة التعلم',
              builder: (context, options) => ReferenceHeroDeck(
                    title: 'قاعة التعلم · الوسائط التفاعلية',
                    subtitle:
                        'شاهد واستمع ودوّن وأدر محاضراتك من واجهة واحدة. الملفات المحلية لا تُنسخ تلقائياً إلى التخزين.',
                    icon: Icons.play_circle_outline_rounded,
                    compact: options.compact,
                    metrics: options.showCharts
                        ? [
                            PremiumStat(
                                label: 'مشاريع محفوظة',
                                count: projects.length,
                                icon: Icons.video_library_outlined),
                            PremiumStat(
                                label: 'مقاطع تفريغ',
                                count: cues.length,
                                icon: Icons.closed_caption_outlined),
                            PremiumStat(
                                label: 'مشروع نشط',
                                count: selectedId == null ? 0 : 1,
                                icon: Icons.play_circle_outline),
                            PremiumStat(
                                label: 'مصدر محدد',
                                count: sourceName == null ? 0 : 1,
                                icon: Icons.folder_open_outlined),
                          ]
                        : const [],
                    actions: [
                      ReferenceQuickAction(
                          label: 'مشروع جديد',
                          icon: Icons.add_circle_outline,
                          onTap: newProject),
                      ReferenceQuickAction(
                          label: 'اختيار وسائط',
                          icon: Icons.attach_file_rounded,
                          onTap: pickMedia),
                      ReferenceQuickAction(
                          label: 'حفظ',
                          icon: Icons.save_outlined,
                          onTap: busy || unreadable ? null : save,
                          selected: true),
                    ],
                  )),
          const SizedBox(height: 8),
          const HorizonNotice(
              icon: Icons.info_outline,
              title: 'حدود المعالجة المحلية',
              body:
                  'تتوفر معالجة أساسية لملفات WAV PCM 16-bit وتفريغ يدوي ومعاينة SRT؛ لا يوجد تفريغ آلي أو تحسين ذكي للفيديو.'),
          if (unreadable)
            const HorizonPanel(
                child: Text(
                    'تعذرت قراءة بيانات المشاريع القديمة. الكتابة معطلة لحمايتها.')),
          HorizonFlow(spacing: 8, runSpacing: 8, children: [
            FilledButton.tonalIcon(
                onPressed: processingAudio ? null : enhanceWav,
                icon: const Icon(Icons.graphic_eq),
                label: const Text('معالجة ملف WAV محلياً')),
            if (selectedId != null)
              TextButton.icon(
                  onPressed: deleteProject,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('حذف المشروع')),
          ]),
          const SizedBox(height: 12),
          if (loadingMedia) const LinearProgressIndicator(),
          if (processingAudio) const LinearProgressIndicator(),
          if (audioReport != null)
            HorizonPanel(child: SelectableText(audioReport!)),
          ReferenceSplitLayout(
            primary: HorizonPanel(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  const HorizonSectionHeader(
                      title: 'مشغل المحاضرة',
                      icon: Icons.ondemand_video_outlined,
                      subtitle: 'صوت وفيديو وتحكم بالموضع وسرعة التشغيل'),
                  playbackPanel(),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                        'يبدأ تتبع المشاهدة بعد حفظ المشروع واختيار الملف المطابق. لا تُحتسب القفزات ولا تمنح درجة أو حضوراً.'),
                  ),
                ])),
            secondary: HorizonPanel(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  const HorizonSectionHeader(
                      title: 'تفاصيل الدرس',
                      icon: Icons.edit_note_outlined,
                      subtitle: 'بيانات المصدر وملاحظات الجودة'),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      controller: title,
                      decoration: const InputDecoration(
                          labelText: 'عنوان المحاضرة',
                          border: OutlineInputBorder())),
                  const SizedBox(height: 10),
                  Text(
                      'الملف المرجعي: ${sourceName ?? 'لم يُحدد'}${sourceBytes == null ? '' : ' — $sourceBytes بايت'}'),
                  const SizedBox(height: 10),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.long)
                      ],
                      controller: notes,
                      maxLines: 4,
                      decoration: const InputDecoration(
                          labelText:
                              'ملاحظات الجودة: ضوضاء، صدى، إضاءة، أجزاء غير واضحة',
                          border: OutlineInputBorder())),
                ])),
          ),
          const SizedBox(height: 16),
          Text('تفريغ المحاضرة اليدوي',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            SizedBox(
                width: 150,
                child: TextField(
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(TextLimits.short)
                    ],
                    controller: start,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'البداية بالثواني'))),
            SizedBox(
                width: 150,
                child: TextField(
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(TextLimits.short)
                    ],
                    controller: end,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'النهاية بالثواني'))),
          ]),
          const SizedBox(height: 8),
          TextField(
              inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.long)
              ],
              controller: spoken,
              maxLines: 3,
              decoration: const InputDecoration(
                  labelText: 'الكلام أو الترجمة في هذا المقطع',
                  border: OutlineInputBorder())),
          const SizedBox(height: 8),
          HorizonFlow(spacing: 8, children: [
            FilledButton.tonalIcon(
                onPressed: addCue,
                icon: const Icon(Icons.add_comment),
                label: const Text('إضافة مقطع')),
            OutlinedButton.icon(
                onPressed: previewSrt,
                icon: const Icon(Icons.subtitles),
                label: const Text('معاينة SRT للنسخ')),
            FilledButton.icon(
                onPressed: busy || unreadable ? null : publishLearningMaterial,
                icon: const Icon(Icons.auto_stories),
                label: const Text('تحويل إلى درس أو ملخص')),
            FilledButton.tonalIcon(
                onPressed: busy || unreadable ? null : publishReviewDrafts,
                icon: const Icon(Icons.quiz_outlined),
                label: const Text('إنشاء بطاقات أو أسئلة')),
          ]),
          for (var i = 0; i < cues.length; i++)
            HorizonListRow(
                title: Text(cues[i].text),
                subtitle: Text(
                    '${MediaTranscript.timestamp(cues[i].startMs)} → ${MediaTranscript.timestamp(cues[i].endMs)}'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                      tooltip: 'انتقل إلى المقطع',
                      icon: const Icon(Icons.play_arrow),
                      onPressed: () => seekTo(cues[i].startMs)),
                  IconButton(
                      tooltip: 'حذف المقطع',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => cues.removeAt(i))),
                ])),
          const Divider(),
          Text('المشاريع المحفوظة (${projects.length})',
              style: Theme.of(context).textTheme.titleLarge),
          for (final project in projects)
            HorizonListRow(
                title: Text(project['title']?.toString() ?? 'بلا عنوان'),
                subtitle: Text(project['sourceName']?.toString() ?? ''),
                onTap: () => openProject(project)),
        ]),
      ));
}

WavAudioResult _processWavInBackground(Uint8List data) =>
    WavAudioProcessor.process(data);
