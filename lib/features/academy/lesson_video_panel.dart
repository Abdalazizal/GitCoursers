import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../../core/academy/learning_hall_offline_media.dart';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../../core/academy/learning_hall_playback_cloud.dart';
import 'package:http/http.dart' as http;
import '../../core/academy/learning_hall_vtt.dart';
import '../../app/widgets/academy_premium_menu.dart';
import '../../core/storage/local_store.dart';
import '../../core/academy/learning_hall_video_observation.dart';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../app/widgets/horizon_surfaces.dart';
import '../../core/academy/media_viewing_history.dart';

import '../../core/errors/academy_error_text.dart';

/// Plays a validated HTTPS lesson video. Network playback progress remains
/// intentionally untracked: a stream has no durable local file identity.
/// Retains the controller while going fullscreen and never guesses completion.
class LessonVideoPanel extends StatefulWidget {
  const LessonVideoPanel(
      {super.key,
      required this.url,
      required this.store,
      required this.lessonId,
      required this.lessonTitle,
      required this.sourceVersion,
      this.captionsUrl,
      this.institutionId,
      this.cohortId,
      this.assetSha256});
  final String url, lessonId, lessonTitle, sourceVersion;
  final String? captionsUrl;

  /// Cloud sync is opt-in only when the lesson provides all verified IDs.
  final String? institutionId, cohortId, assetSha256;
  final LocalStore store;

  @override
  State<LessonVideoPanel> createState() => _LessonVideoPanelState();
}

class _LessonVideoPanelState extends State<LessonVideoPanel>
    with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  final LearningHallOfflineMedia _offline = LearningHallOfflineMedia();
  File? _temporaryPlayback;
  bool _offlineBusy = false;
  int _offlineDownloaded = 0;
  int? _offlineTotal;
  bool _offlineAvailable = false;
  String? _offlineMessage;
  String? get _offlineUid => FirebaseAuth.instance.currentUser?.uid;

  Future<void> _checkOffline() async {
    final uid = _offlineUid;
    if (kIsWeb || uid == null) return;
    try {
      final result = await _offline.available(
          uid: uid,
          lessonId: widget.lessonId,
          sourceVersion: widget.sourceVersion);
      if (mounted) setState(() => _offlineAvailable = result);
    } catch (_) {
      if (mounted) setState(() => _offlineAvailable = false);
    }
  }

  Future<void> _downloadOffline() async {
    final uid = _offlineUid;
    if (kIsWeb ||
        uid == null ||
        _offlineBusy ||
        widget.institutionId == null ||
        widget.cohortId == null) {
      return;
    }
    setState(() {
      _offlineBusy = true;
      _offlineDownloaded = 0;
      _offlineTotal = null;
      _offlineMessage = 'التحقق من صلاحية تنزيل الدرس…';
    });
    try {
      final response =
          await FirebaseFunctions.instanceFor(region: 'us-central1')
              .sessionCallable('academyLearningHallOfflineEntitlement')
              .call({
        'institutionId': widget.institutionId,
        'cohortId': widget.cohortId,
        'lessonId': widget.lessonId,
        'action': 'issue',
        'requestedSeconds': 86400,
      });
      final lease = Map<String, dynamic>.from(response.data as Map);
      final expiry = DateTime.fromMillisecondsSinceEpoch(
          (lease['expiresAtMs'] as num).toInt(),
          isUtc: true);
      final serverNow = (lease['serverNowMs'] as num).toInt();
      final hash = lease['assetSha256'] as String;
      final size = (lease['sizeBytes'] as num).toInt();
      final source = lease['sourceVersion'] as String;
      final url = Uri.parse(lease['downloadUrl'] as String);
      if (source != widget.sourceVersion ||
          (widget.assetSha256 != null && widget.assetSha256 != hash) ||
          (DateTime.now().toUtc().millisecondsSinceEpoch - serverNow).abs() >
              const Duration(minutes: 10).inMilliseconds) {
        throw StateError('offline_lease_asset_or_clock_mismatch');
      }
      await _offline.download(
          uid: uid,
          lessonId: widget.lessonId,
          sourceVersion: source,
          url: url,
          verifiedExpiry: expiry,
          expectedSha256: hash,
          expectedBytes: size,
          progress: (done, total) {
            if (mounted) {
              setState(() {
                _offlineDownloaded = done;
                _offlineTotal = total;
              });
            }
          });
      if (mounted) {
        setState(() => _offlineMessage = 'اكتمل تنزيل الدرس المشفر.');
      }
      await _checkOffline();
    } catch (_) {
      if (mounted) {
        setState(() => _offlineMessage =
            'توقف التنزيل أو تعذر إكماله. يمكنك المحاولة مجددًا لاستئناف الأجزاء المحفوظة.');
      }
    } finally {
      if (mounted) setState(() => _offlineBusy = false);
    }
  }

  void _pauseOffline() {
    _offline.pauseTransfer();
    if (mounted) {
      setState(() => _offlineMessage =
          'تم إيقاف النقل. اضغط تنزيل الدرس لاستئناف الأجزاء المشفرة.');
    }
  }

  Future<void> _removeOffline() async {
    final uid = _offlineUid;
    if (uid == null || _offlineBusy) return;
    setState(() => _offlineBusy = true);
    try {
      await _controller?.pause();
      await _offline.delete(
          uid: uid,
          lessonId: widget.lessonId,
          sourceVersion: widget.sourceVersion);
      if (mounted) {
        setState(() {
          _offlineAvailable = false;
          _offlineMessage = 'حُذف تنزيل الدرس من الجهاز.';
        });
      }
    } catch (_) {
      if (mounted) setState(() => _offlineMessage = 'تعذر حذف التنزيل.');
    } finally {
      if (mounted) setState(() => _offlineBusy = false);
    }
  }

  Future<void> _playOffline() async {
    final uid = _offlineUid;
    if (uid == null || _offlineBusy) return;
    setState(() => _offlineBusy = true);
    try {
      final temporary = await _offline.openTemporary(
          uid: uid,
          lessonId: widget.lessonId,
          sourceVersion: widget.sourceVersion);
      final replacement = VideoPlayerController.file(temporary);
      try {
        await replacement.initialize();
      } catch (_) {
        await replacement.dispose();
        await temporary.delete();
        rethrow;
      }
      if (!mounted || _disposed) {
        await replacement.dispose();
        await temporary.delete();
        return;
      }
      final old = _controller;
      final oldTemp = _temporaryPlayback;
      _watchTimer?.cancel();
      setState(() {
        _controller = replacement;
        _temporaryPlayback = temporary;
      });
      await old?.dispose();
      if (oldTemp != null && await oldTemp.exists()) await oldTemp.delete();
      await replacement.play();
      _watchTimer = Timer.periodic(const Duration(seconds: 4), (_) {
        unawaited(_checkpoint());
      });
      if (mounted) {
        setState(() =>
            _offlineMessage = 'تشغيل النسخة المحلية؛ لا يُحتسب حضور رسمي.');
      }
    } catch (_) {
      if (mounted) {
        setState(() =>
            _offlineMessage = 'النسخة المحلية غير صالحة أو انتهى ترخيصها.');
      }
    } finally {
      if (mounted) setState(() => _offlineBusy = false);
    }
  }

  bool _loading = true;
  List<LearningHallCue> _cues = const [];
  bool _captionsEnabled = true;
  String? _captionError;
  bool _failed = false;
  Timer? _watchTimer;
  Map<String, dynamic>? _identity;
  DateTime? _sampleAt;
  int? _samplePosition;
  bool _samplePlaying = false;
  bool _saving = false;
  bool _flushRequested = false;
  bool _disposed = false;
  bool _controllerDisposed = false;
  int _pendingMs = 0;
  int _lastSavedPosition = -1;
  String? _observationsWarning;
  LearningHallPlaybackCloud get _cloud => LearningHallPlaybackCloud();
  int _cloudRevision = 0;
  bool _cloudBusy = false;
  bool _cloudQueued = false;
  int _cloudLastPosition = -1;
  String? _cloudWarning;

  bool get _cloudConfigured =>
      widget.institutionId != null &&
      widget.cohortId != null &&
      widget.assetSha256 != null;

  Future<void> _restoreCloud(VideoPlayerController controller) async {
    if (!_cloudConfigured || FirebaseAuth.instance.currentUser == null) return;
    try {
      final result = await _cloud.read(
          institutionId: widget.institutionId!,
          cohortId: widget.cohortId!,
          lessonId: widget.lessonId,
          assetSha256: widget.assetSha256!);
      final point = result['checkpoint'];
      if (point is! Map || _disposed || !identical(controller, _controller)) {
        return;
      }
      final duration = controller.value.duration.inMilliseconds;
      if (point['durationMs'] != duration ||
          point['positionMs'] is! int ||
          point['revision'] is! int) {
        return;
      }
      _cloudRevision = point['revision'] as int;
      final cloudPosition = point['positionMs'] as int;
      // Never rewind a locally resumed lesson when a second device is behind.
      if (cloudPosition > controller.value.position.inMilliseconds &&
          cloudPosition < duration) {
        await controller.seekTo(Duration(milliseconds: cloudPosition));
      }
    } catch (_) {
      _cloudWarning = 'تعذرت استعادة المشاهدة السحابية؛ السجل المحلي محفوظ.';
    }
  }

  Future<void> _syncCloud() async {
    final controller = _controller;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (!_cloudConfigured ||
        uid == null ||
        controller == null ||
        !controller.value.isInitialized) {
      return;
    }
    if (_cloudBusy) {
      _cloudQueued = true;
      return;
    }
    final position = controller.value.position.inMilliseconds;
    final duration = controller.value.duration.inMilliseconds;
    if (duration <= 0 ||
        duration > 86400000 ||
        position == _cloudLastPosition) {
      return;
    }
    _cloudBusy = true;
    try {
      final response = await _cloud.save(
          institutionId: widget.institutionId!,
          cohortId: widget.cohortId!,
          lessonId: widget.lessonId,
          assetSha256: widget.assetSha256!,
          studentId: uid,
          positionMs: position.clamp(0, duration).toInt(),
          durationMs: duration,
          revision: _cloudRevision);
      final point = response['checkpoint'];
      if (point is Map && point['revision'] is int) {
        _cloudRevision = point['revision'] as int;
        if (response['conflict'] == true) {
          // Retry using the server revision; never overwrite official progress.
          _cloudQueued = true;
        } else {
          _cloudLastPosition = position;
          _cloudWarning = null;
        }
      }
    } catch (_) {
      _cloudWarning = 'تعذرت مزامنة المشاهدة؛ سيبقى التقدم المحلي محفوظًا.';
    } finally {
      _cloudBusy = false;
      if (_cloudQueued) {
        _cloudQueued = false;
        unawaited(_syncCloud());
      }
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    try {
      _identity = LearningHallVideoObservation.initial(
          lessonId: widget.lessonId,
          title: widget.lessonTitle,
          url: widget.url,
          sourceVersion: widget.sourceVersion);
    } catch (e) {
      _observationsWarning =
          'تعذر تسجيل مشاهدة محلية لهذا الرابط: ${describeError(e)}';
    }
    _start();
    unawaited(_checkOffline());
    unawaited(_loadCaptions());
  }

  Future<void> _loadCaptions() async {
    final raw = widget.captionsUrl;
    if (raw == null || raw.trim().isEmpty) return;
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      if (mounted) {
        setState(() => _captionError = 'رابط الترجمة يجب أن يكون HTTPS');
      }
      return;
    }
    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200 ||
          response.bodyBytes.length > 1024 * 1024) {
        throw const FormatException('تعذر جلب ملف الترجمة');
      }
      final cues = LearningHallVtt.parse(response.body);
      if (mounted && !_disposed) setState(() => _cues = cues);
    } catch (_) {
      if (mounted && !_disposed) {
        setState(() => _captionError = 'تعذر تحميل الترجمة');
      }
    }
  }

  Widget _videoWithCaptions(VideoPlayerController controller) =>
      ValueListenableBuilder<VideoPlayerValue>(
          valueListenable: controller,
          builder: (context, value, _) =>
              Stack(fit: StackFit.expand, children: [
                VideoPlayer(controller),
                if (_captionsEnabled && _cues.isNotEmpty)
                  Align(
                      alignment: Alignment.bottomCenter,
                      child: IgnorePointer(
                          child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(
                                  LearningHallVtt.at(
                                      _cues, value.position.inMilliseconds),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 17,
                                      backgroundColor: Color(0xCC000000)))))),
              ]));

  Future<void> _start() async {
    final uri = Uri.tryParse(widget.url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      if (mounted && !_disposed) {
        setState(() {
          _failed = true;
          _loading = false;
        });
      }
      return;
    }
    final controller = VideoPlayerController.networkUrl(uri);
    _controller = controller;
    try {
      await controller.initialize();
      if (_disposed || !identical(_controller, controller)) {
        // dispose() owns the controller after widget teardown.
        if (!_controllerDisposed) {
          _controllerDisposed = true;
          await controller.dispose();
        }
        return;
      }
      if (_identity != null) {
        try {
          final records =
              widget.store.readRecords(LearningHallVideoObservation.key);
          final errors = LearningHallVideoObservation.validate(records);
          if (errors.isNotEmpty) throw FormatException(errors.first);
          final old =
              records.where((r) => r['id'] == _identity!['id']).firstOrNull;
          if (old != null && old['sourceVersion'] == widget.sourceVersion) {
            final at = LearningHallVideoObservation.resumeMs(
                old, controller.value.duration.inMilliseconds);
            if (at > 0) await controller.seekTo(Duration(milliseconds: at));
            if (_disposed || !identical(_controller, controller)) {
              await controller.dispose();
              return;
            }
          }
          await _restoreCloud(controller);
          if (_disposed || !identical(_controller, controller)) return;
          _watchTimer = Timer.periodic(const Duration(seconds: 4), (_) {
            unawaited(_checkpoint());
            unawaited(_syncCloud());
          });
        } catch (e) {
          _observationsWarning =
              'تعذر استعادة سجل المشاهدة؛ لن يُستبدل السجل التالف: ${describeError(e)}';
        }
      }
    } catch (_) {
      _failed = true;
    }
    if (!mounted || _disposed) return;
    setState(() => _loading = false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed) return;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      // A backgrounded player must not count time as continuous viewing.
      unawaited(_checkpoint());
      unawaited(_syncCloud());
      _samplePlaying = false;
      unawaited(_controller?.pause() ?? Future<void>.value());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disposed = true;
    _watchTimer?.cancel();
    // A final best-effort flush; only the user's device-local journal changes.
    unawaited(_checkpoint());
    unawaited(_syncCloud());
    if (!_controllerDisposed) {
      _controllerDisposed = true;
      _controller?.dispose();
    }
    // The decrypted temporary playback copy is deleted when the player closes.
    final temporary = _temporaryPlayback;
    if (temporary != null) {
      unawaited(Future<void>(() async {
        // Allow the video player native handle to close before deletion.
        await Future<void>.delayed(const Duration(milliseconds: 500));
        try {
          if (await temporary.exists()) await temporary.delete();
        } catch (_) {}
      }));
    }
    _offline.close();
    super.dispose();
  }

  Future<void> _checkpoint() async {
    final controller = _controller;
    final identity = _identity;
    if (_saving) {
      // Do not silently drop a lifecycle checkpoint while a write is in flight.
      _flushRequested = true;
      return;
    }
    if (controller == null ||
        identity == null ||
        !controller.value.isInitialized) {
      return;
    }
    final value = controller.value;
    final at = DateTime.now().toUtc();
    final position = value.position.inMilliseconds;
    final duration = value.duration.inMilliseconds;
    if (duration <= 0 || duration > 86400000) return;
    final before = _samplePosition, lastTime = _sampleAt;
    if (before != null && lastTime != null) {
      _pendingMs += LearningHallVideoObservation.observation(
          beforeMs: before,
          afterMs: position,
          elapsedMs: at.difference(lastTime).inMilliseconds,
          speed: value.playbackSpeed,
          continuous: _samplePlaying && value.isPlaying);
    }
    _samplePosition = position;
    _sampleAt = at;
    _samplePlaying = value.isPlaying;
    if (_pendingMs == 0 && _lastSavedPosition == position) return;
    _saving = true;
    try {
      final original = widget.store.read(LearningHallVideoObservation.key);
      final records =
          widget.store.readRecords(LearningHallVideoObservation.key);
      final next = LearningHallVideoObservation.record(
          current: records,
          identity: identity,
          positionMs: position.clamp(0, duration).toInt(),
          durationMs: duration,
          watchedIncrementMs: _pendingMs.clamp(0, 120000).toInt(),
          now: at);
      await widget.store.writeRecordsBatch(
          {LearningHallVideoObservation.key: next},
          expectedRaw: {LearningHallVideoObservation.key: original});
      _pendingMs = 0;
      _lastSavedPosition = position;
    } catch (e) {
      _observationsWarning = 'لم يحفظ سجل المشاهدة المحلي: ${describeError(e)}';
    } finally {
      _saving = false;
      if (_flushRequested) {
        _flushRequested = false;
        // Retry after the prior compare-and-swap finishes, including during
        // widget teardown. This only writes the private local journal.
        unawaited(_checkpoint());
      }
    }
  }

  Future<void> _searchCaptions(VideoPlayerController controller) async {
    final query = TextEditingController();
    await showDialog<void>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [query],
            child: StatefulBuilder(builder: (ctx, refresh) {
              final needle = query.text.trim().toLowerCase();
              final matches = needle.isEmpty
                  ? <LearningHallCue>[]
                  : _cues
                      .where((cue) => cue.text.toLowerCase().contains(needle))
                      .take(100)
                      .toList();
              return AlertDialog(
                  title: const Text('البحث في نص الفيديو'),
                  content: SizedBox(
                      width: 480,
                      height: 380,
                      child: Column(children: [
                        TextField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.short)
                            ],
                            controller: query,
                            onChanged: (_) => refresh(() {}),
                            decoration: const InputDecoration(
                                labelText: 'كلمة أو عبارة')),
                        Expanded(
                            child: ListView.builder(
                                itemCount: matches.length,
                                itemBuilder: (_, i) => ListTile(
                                    title: Text(matches[i].text),
                                    subtitle: Text(
                                        MediaViewingHistory.formatDuration(
                                            matches[i].startMs)),
                                    onTap: () {
                                      controller.seekTo(Duration(
                                          milliseconds: matches[i].startMs));
                                      Navigator.pop(ctx);
                                    }))),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق'))
                  ]);
            })));
    query.dispose();
  }

  Future<void> _bookmark() async {
    final identity = _identity, controller = _controller;
    if (identity == null || controller == null || _saving) return;
    await _checkpoint();
    if (!mounted || _saving) return;
    final nameController = TextEditingController();
    final label = await showDialog<String>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [nameController],
            child: AlertDialog(
              title: const Text('علامة زمنية على فيديو الدرس'),
              content: TextField(
                controller: nameController,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'عنوان العلامة'),
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () {
                      if (nameController.text.trim().isNotEmpty) {
                        Navigator.pop(ctx, nameController.text.trim());
                      }
                    },
                    child: const Text('حفظ')),
              ],
            )));
    nameController.dispose();
    if (label == null) return;
    try {
      final original = widget.store.read(LearningHallVideoObservation.key);
      final current =
          widget.store.readRecords(LearningHallVideoObservation.key);
      final next = LearningHallVideoObservation.bookmark(
          current: current,
          recordId: identity['id'] as String,
          positionMs: controller.value.position.inMilliseconds,
          label: label);
      await widget.store.writeRecordsBatch(
          {LearningHallVideoObservation.key: next},
          expectedRaw: {LearningHallVideoObservation.key: original});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('حُفظت العلامة محليًا دون تغيير التقدم الرسمي.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('لم تُحفظ العلامة: ${describeError(e)}')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (_loading) {
      return const SizedBox(
          height: 180, child: Center(child: CircularProgressIndicator()));
    }
    if (_failed || controller == null || !controller.value.isInitialized) {
      return const HorizonNotice(
          icon: Icons.videocam_off_outlined,
          title: 'تعذّر تشغيل فيديو الدرس',
          body:
              'تحقق من الاتصال بالإنترنت ومن أن الرابط يشير إلى ملف فيديو مباشر.',
          isError: true);
    }
    final ratio = controller.value.aspectRatio > 0
        ? controller.value.aspectRatio
        : 16 / 9;
    return HorizonPanel(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: HorizonSectionHeader(
                title: 'مشغل فيديو الدرس',
                icon: Icons.ondemand_video_outlined,
                subtitle: 'تحكم في المشاهدة والسرعة والشاشة الكاملة',
              ),
            ),
            ClipRRect(
                borderRadius: AcademyDesignMetrics.scaled(context, 15),
                child: AspectRatio(
                    aspectRatio: ratio, child: _videoWithCaptions(controller))),
            if (!kIsWeb && _offlineUid != null)
              Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Wrap(spacing: 8, children: [
                    if (_offlineAvailable)
                      TextButton.icon(
                          onPressed: _offlineBusy ? null : _playOffline,
                          icon: const Icon(Icons.play_circle_outline),
                          label: const Text('تشغيل النسخة المحلية')),
                    if (_offlineAvailable)
                      TextButton.icon(
                          onPressed: _offlineBusy ? null : _removeOffline,
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('حذف التنزيل')),
                    if (!_offlineAvailable &&
                        widget.institutionId != null &&
                        widget.cohortId != null)
                      TextButton.icon(
                          onPressed: _offlineBusy ? null : _downloadOffline,
                          icon: const Icon(Icons.download_for_offline_outlined),
                          label: const Text('تنزيل الدرس مشفرًا')),
                    if (_offlineBusy)
                      TextButton.icon(
                          onPressed: _pauseOffline,
                          icon: const Icon(Icons.pause_circle_outline),
                          label: const Text('إيقاف التنزيل')),
                    if (_offlineBusy && _offlineDownloaded > 0)
                      Text(
                          'تم تنزيل $_offlineDownloaded من ${_offlineTotal ?? '؟'} بايت'),
                    if (!_offlineAvailable &&
                        (widget.institutionId == null ||
                            widget.cohortId == null))
                      const Text(
                          'التنزيل غير متاح دون بيانات الشعبة والمؤسسة.'),
                    if (_offlineMessage != null) Text(_offlineMessage!),
                  ])),
            _LessonTransport(
                controller: controller,
                onBookmark: _bookmark,
                captions: _cues,
                captionsEnabled: _captionsEnabled,
                onFullscreen: () async {
                  await Navigator.of(context).push<void>(MaterialPageRoute(
                      builder: (_) => _FullScreenLessonPlayer(
                          controller: controller,
                          onBookmark: _bookmark,
                          captions: _cues,
                          captionsEnabled: _captionsEnabled)));
                  if (!_disposed) {
                    await _checkpoint();
                    await _syncCloud();
                  }
                }),
            if (_cues.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(children: [
                    TextButton.icon(
                        onPressed: () => setState(
                            () => _captionsEnabled = !_captionsEnabled),
                        icon: const Icon(Icons.closed_caption_outlined),
                        label: Text(_captionsEnabled
                            ? 'إخفاء الترجمة'
                            : 'إظهار الترجمة')),
                    TextButton.icon(
                        onPressed: () => _searchCaptions(controller),
                        icon: const Icon(Icons.search),
                        label: const Text('بحث في الترجمة')),
                  ])),
            if (_captionError != null)
              Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(_captionError!)),
            if (_cloudWarning != null)
              Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(_cloudWarning!)),
            if (_observationsWarning != null)
              Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(_observationsWarning!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error))),
            ValueListenableBuilder<int>(
                valueListenable: widget.store.revision,
                builder: (context, _, __) {
                  try {
                    final rows = widget.store
                        .readRecords(LearningHallVideoObservation.key);
                    final marks = rows
                        .where((r) => r['id'] == _identity?['id'])
                        .expand(
                            (r) => (r['bookmarks'] as List).whereType<Map>())
                        .toList();
                    if (marks.isEmpty) return const SizedBox.shrink();
                    return Padding(
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                        child: Wrap(spacing: 6, runSpacing: 6, children: [
                          for (final m in marks)
                            ActionChip(
                              avatar: const Icon(Icons.bookmark_border_rounded,
                                  size: 16),
                              label: Text('${m['label']} · '
                                  '${MediaViewingHistory.formatDuration(m['atMs'] as int)}'),
                              onPressed: () => controller.seekTo(
                                  Duration(milliseconds: m['atMs'] as int)),
                            ),
                        ]));
                  } catch (_) {
                    return const SizedBox.shrink();
                  }
                }),
          ],
        ));
  }
}

/// One playback toolbar shared by the inline and fullscreen modes. Every
/// action operates on the real VideoPlayerController, not an imitation timer.
class _LessonTransport extends StatelessWidget {
  const _LessonTransport(
      {required this.controller,
      this.onFullscreen,
      this.onBookmark,
      this.captions = const [],
      this.captionsEnabled = true});
  final VideoPlayerController controller;
  final VoidCallback? onFullscreen, onBookmark;
  final List<LearningHallCue> captions;
  final bool captionsEnabled;

  void _seekBy(VideoPlayerValue value, int seconds) {
    final end = value.duration.inMilliseconds;
    if (end <= 0) return;
    final destination =
        (value.position.inMilliseconds + seconds * 1000).clamp(0, end).toInt();
    controller.seekTo(Duration(milliseconds: destination));
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: controller,
        builder: (context, value, _) => Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 8, 10),
          child: Column(children: [
            VideoProgressIndicator(controller,
                allowScrubbing: true,
                padding:
                    const EdgeInsets.symmetric(vertical: 6, horizontal: 8)),
            Row(children: [
              IconButton(
                  tooltip: value.isPlaying ? 'إيقاف مؤقت' : 'تشغيل',
                  onPressed: () =>
                      value.isPlaying ? controller.pause() : controller.play(),
                  icon: Icon(value.isPlaying
                      ? Icons.pause_circle_filled_rounded
                      : Icons.play_circle_fill_rounded)),
              IconButton(
                  tooltip: 'العودة 10 ثوانٍ',
                  onPressed: () => _seekBy(value, -10),
                  icon: const Icon(Icons.replay_10_rounded)),
              IconButton(
                  tooltip: 'التقدم 10 ثوانٍ',
                  onPressed: () => _seekBy(value, 10),
                  icon: const Icon(Icons.forward_10_rounded)),
              Expanded(
                  child: FittedBox(
                      alignment: AlignmentDirectional.centerStart,
                      fit: BoxFit.scaleDown,
                      child: Text(
                          '${MediaViewingHistory.formatDuration(value.position.inMilliseconds)} / '
                          '${MediaViewingHistory.formatDuration(value.duration.inMilliseconds)}',
                          style: Theme.of(context).textTheme.labelSmall))),
              PopupMenuButton<double>(
                constraints: const BoxConstraints(
                    minWidth: 210, maxWidth: 350, maxHeight: 430),
                position: PopupMenuPosition.under,
                tooltip: 'سرعة التشغيل',
                onSelected: (speed) => controller.setPlaybackSpeed(speed),
                itemBuilder: (_) => [
                  for (final speed in const [.75, 1.0, 1.25, 1.5, 2.0])
                    AcademyPremiumMenu.action<double>(
                        speed, '$speed×', Icons.speed_rounded,
                        selected: speed == value.playbackSpeed)
                ],
                child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text('${value.playbackSpeed}×',
                        style: Theme.of(context).textTheme.labelMedium)),
              ),
              if (onBookmark != null)
                IconButton(
                    tooltip: 'حفظ علامة عند الموضع الحالي',
                    onPressed: onBookmark,
                    icon: const Icon(Icons.bookmark_add_outlined)),
              if (onFullscreen != null)
                IconButton(
                    tooltip: 'عرض بملء الشاشة',
                    onPressed: onFullscreen,
                    icon: const Icon(Icons.fullscreen_rounded)),
            ]),
          ]),
        ),
      );
}

/// Reuses the original video controller so fullscreen does not reset progress
/// and never creates a duplicate download or stored viewing-history entry.
class _FullScreenLessonPlayer extends StatelessWidget {
  const _FullScreenLessonPlayer(
      {required this.controller,
      this.onBookmark,
      this.captions = const [],
      this.captionsEnabled = true});
  final VideoPlayerController controller;
  final List<LearningHallCue> captions;
  final bool captionsEnabled;
  final VoidCallback? onBookmark;

  @override
  Widget build(BuildContext context) {
    final aspect = controller.value.aspectRatio > 0
        ? controller.value.aspectRatio
        : 16 / 9;
    return Scaffold(
      backgroundColor: const Color(0xFF07191F),
      appBar: AcademyAppBar(
          title: const Text('مشاهدة الدرس'),
          backgroundColor: const Color(0xFF07191F),
          foregroundColor: Colors.white),
      body: SafeArea(
          child: Center(
              child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1250),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
              child: AspectRatio(
                  aspectRatio: aspect,
                  child: ValueListenableBuilder<VideoPlayerValue>(
                      valueListenable: controller,
                      builder: (context, value, _) =>
                          Stack(fit: StackFit.expand, children: [
                            VideoPlayer(controller),
                            if (captionsEnabled && captions.isNotEmpty)
                              Align(
                                  alignment: Alignment.bottomCenter,
                                  child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Text(
                                          LearningHallVtt.at(captions,
                                              value.position.inMilliseconds),
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 18,
                                              backgroundColor:
                                                  Color(0xCC000000))))),
                          ])))),
          _LessonTransport(controller: controller, onBookmark: onBookmark),
        ]),
      ))),
    );
  }
}
