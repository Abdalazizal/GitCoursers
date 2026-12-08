import '../../app/widgets/academy_app_bar.dart';
import 'widgets/academy_snow_scope.dart';
import '../../app/widgets/academy_premium_menu.dart';
import 'dart:async';

import '../../app/widgets/horizon_motion_list.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/academy/audio_listening.dart';
import '../../core/storage/local_store.dart';

import '../../core/errors/academy_error_text.dart';

/// Plays a lesson audio file from the device and keeps the listening position,
/// speed, bookmarks and notes. Access checks belong to the server and are not
/// enforced here: this screen only plays files the learner chooses on device.
class AudioLessonScreen extends StatefulWidget {
  const AudioLessonScreen(
      {super.key,
      required this.store,
      required this.lessonId,
      required this.title});
  final LocalStore store;
  final String lessonId;
  final String title;
  @override
  State<AudioLessonScreen> createState() => _AudioLessonScreenState();
}

class _AudioLessonScreenState extends State<AudioLessonScreen> {
  final AudioPlayer _player = AudioPlayer();
  final List<StreamSubscription<dynamic>> _subs = [];
  Timer? _autosave;
  String status = 'unloaded';
  String? message;
  String? fileName;
  Map<String, dynamic> record = {};
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  final notesCtl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _subs.add(_player.positionStream.listen((p) {
      if (mounted) setState(() => position = p);
    }));
    _subs.add(_player.durationStream.listen((d) {
      if (mounted && d != null) setState(() => duration = d);
    }));
    _subs.add(_player.playerStateStream.listen((s) {
      if (s.processingState == ProcessingState.completed) {
        _finish();
      }
    }));
  }

  @override
  void dispose() {
    _autosave?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    _saveNow();
    _player.dispose();
    notesCtl.dispose();
    super.dispose();
  }

  void _toast(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  /// Moves the lifecycle; a refused move is shown to the learner.
  bool _move(String to) {
    try {
      status = AudioListening.change(status, to);
      message = null;
      return true;
    } catch (e) {
      message = e is StateError ? e.message : '$e';
      return false;
    }
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform
        .pickFiles(type: FileType.audio, withData: true);
    final file = result?.files.single;
    if (file == null) return;
    final path = file.path;
    final name = file.name;
    // Browsers do not expose a local file system path. Load bounded memory
    // bytes for web; Android can continue streaming the private local path.
    if (file.size > 12 * 1024 * 1024) {
      _fail('ملف الصوت أكبر من 12 MiB؛ اختر ملفًا أصغر.');
      return;
    }
    if ((path == null || kIsWeb) && file.bytes == null) {
      _fail('تعذّر قراءة ملف الصوت على هذه المنصة');
      return;
    }
    final unsupported = AudioListening.unsupportedMessage(name);
    if (unsupported != null) {
      _fail(unsupported);
      return;
    }
    await _load(path, name, bytes: file.bytes);
  }

  void _fail(String text) {
    setState(() {
      _move('failed');
      message = text;
    });
  }

  Future<void> _load(String? path, String name, {Uint8List? bytes}) async {
    await _saveNow();
    if (status != 'unloaded') {
      setState(() => _move('unloaded'));
    }
    try {
      final ext = name.split('.').last.toLowerCase();
      final mime = switch (ext) {
        'mp3' => 'audio/mpeg',
        'm4a' => 'audio/mp4',
        'ogg' => 'audio/ogg',
        _ => 'audio/wav',
      };
      final d = !kIsWeb && path != null
          ? await _player.setFilePath(path)
          : await _player.setAudioSource(
              AudioSource.uri(Uri.dataFromBytes(bytes!, mimeType: mime)));
      final saved = AudioListening.find(_records(), widget.lessonId, name);
      record = saved.isEmpty
          ? AudioListening.newRecord(
              lessonId: widget.lessonId,
              sourceRef: name,
              contentType: 'audio/${name.split('.').last.toLowerCase()}',
              now: DateTime.now())
          : saved;
      final knownDuration = d?.inMilliseconds ?? 0;
      await _player.setSpeed((record['speed'] as num).toDouble());
      await _player.seek(Duration(
          milliseconds: AudioListening.clampPosition(
              (record['positionMs'] as int?) ?? 0, knownDuration)));
      notesCtl.text = (record['notes'] ?? '').toString();
      if (!mounted) return;
      setState(() {
        fileName = name;
        duration = d ?? Duration.zero;
        position = Duration(milliseconds: (record['positionMs'] as int?) ?? 0);
        _move('ready');
      });
    } catch (e) {
      if (mounted) _fail('تعذّر فتح الملف: الترميز غير مدعوم أو الملف تالف');
    }
  }

  List<Map<String, dynamic>> _records() =>
      widget.store.readRecords(AudioListening.storageKey);

  Future<void> _saveNow() async {
    if (fileName == null || record.isEmpty) return;
    try {
      final updated = AudioListening.savePosition(record,
          positionMs: _player.position.inMilliseconds,
          durationMs:
              _player.duration?.inMilliseconds ?? duration.inMilliseconds,
          now: DateTime.now());
      record = updated;
      await widget.store.writeRecords(AudioListening.storageKey,
          AudioListening.upsert(_records(), updated));
    } catch (e) {
      _toast('تعذّر حفظ موضع الاستماع: ${describeError(e)}');
    }
  }

  Future<void> _play() async {
    if (fileName == null) return;
    if (!_move('playing')) {
      setState(() {});
      return;
    }
    setState(() {});
    _autosave?.cancel();
    _autosave = Timer.periodic(const Duration(seconds: 10), (_) => _saveNow());
    unawaited(_player.play());
  }

  Future<void> _pause() async {
    await _player.pause();
    _autosave?.cancel();
    setState(() => _move('paused'));
    await _saveNow();
  }

  Future<void> _finish() async {
    _autosave?.cancel();
    if (!mounted) return;
    setState(() => _move('completed'));
    await _saveNow();
  }

  Future<void> _setSpeed(double speed) async {
    try {
      record = AudioListening.setSpeed(record, speed, now: DateTime.now());
      await _player.setSpeed(speed);
      await _saveNow();
      if (mounted) setState(() {});
    } catch (e) {
      _toast(describeError(e));
    }
  }

  Future<void> _addBookmark() async {
    try {
      record = AudioListening.addBookmark(record,
          positionMs: _player.position.inMilliseconds,
          label: '',
          now: DateTime.now());
      await _saveNow();
      if (mounted) setState(() {});
    } catch (e) {
      _toast(describeError(e));
    }
  }

  Future<void> _removeBookmark(int index) async {
    record = AudioListening.removeBookmark(record, index);
    await _saveNow();
    if (mounted) setState(() {});
  }

  Future<void> _saveNotes() async {
    record = {...record, 'notes': notesCtl.text.trim()};
    await _saveNow();
    _toast('حُفظت الملاحظات');
  }

  String _time(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final speed = (record['speed'] as num?)?.toDouble() ?? 1.0;
    final bookmarks = ((record['bookmarks'] as List?) ?? const [])
        .cast<Map<String, dynamic>>();
    final total = duration.inMilliseconds;
    final pos =
        position.inMilliseconds.clamp(0, total == 0 ? 0 : total).toDouble();
    final percentDone = AudioListening.percent(position.inMilliseconds, total);
    final playing = status == 'playing';
    return Scaffold(
      appBar: AcademyAppBar(
          title: Text('استماع: ${widget.title}'),
          bottom: const HorizonAppBarAccent()),
      body: HorizonListView
          .children(padding: const EdgeInsets.all(16), children: [
        HorizonPanel(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('الحالة: ${AudioListening.stateLabels[status] ?? status}',
              style: theme.textTheme.titleMedium),
          if (fileName != null) Text('الملف: $fileName'),
          if (message != null)
            Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(message!,
                    style: TextStyle(color: theme.colorScheme.error))),
        ])),
        const SizedBox(height: 10),
        FilledButton.icon(
            onPressed: status == 'failed' || playing ? null : _pickFile,
            icon: const Icon(Icons.library_music_outlined),
            label:
                Text(fileName == null ? 'اختر ملف الصوت' : 'اختر ملفاً آخر')),
        const SizedBox(height: 14),
        if (fileName != null) ...[
          Slider(
              value: pos,
              max: total == 0 ? 1 : total.toDouble(),
              onChanged: total == 0
                  ? null
                  : (v) => _player.seek(Duration(milliseconds: v.round()))),
          Row(children: [
            Text(_time(position)),
            const Spacer(),
            Text(_time(duration)),
          ]),
          Text('أُنجز $percentDone%'),
          const SizedBox(height: 8),
          Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                IconButton.filled(
                    tooltip: playing ? 'إيقاف مؤقت' : 'تشغيل',
                    onPressed:
                        status == 'failed' ? null : (playing ? _pause : _play),
                    icon: Icon(playing ? Icons.pause : Icons.play_arrow)),
                OutlinedButton.icon(
                    onPressed: _addBookmark,
                    icon: const Icon(Icons.bookmark_add_outlined),
                    label: const Text('علامة هنا')),
                PopupMenuButton<double>(
                    constraints: const BoxConstraints(
                        minWidth: 210, maxWidth: 350, maxHeight: 430),
                    position: PopupMenuPosition.under,
                    tooltip: 'السرعة',
                    onSelected: _setSpeed,
                    itemBuilder: (_) => [
                          for (final s in AudioListening.speeds)
                            AcademyPremiumMenu.action<double>(
                                s, '$s×', Icons.speed_rounded,
                                selected: s == speed)
                        ],
                    child: Chip(label: Text('السرعة ${speed}x'))),
              ]),
          const SizedBox(height: 14),
          Text('العلامات', style: theme.textTheme.titleSmall),
          if (bookmarks.isEmpty)
            const HorizonInlineEmpty('لا توجد علامات بعد.'),
          for (var i = 0; i < bookmarks.length; i++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.bookmark_outline),
              title: Text(
                  '${bookmarks[i]['label']} · ${_time(Duration(milliseconds: bookmarks[i]['positionMs'] as int))}'),
              onTap: () => _player.seek(
                  Duration(milliseconds: bookmarks[i]['positionMs'] as int)),
              trailing: IconButton(
                  tooltip: 'حذف العلامة',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _removeBookmark(i)),
            ),
          const SizedBox(height: 14),
          TextField(
              controller: notesCtl,
              maxLines: 4,
              maxLength: 2000,
              decoration: const InputDecoration(
                  labelText: 'ملاحظات وتفريغ مرجعي (نص حر)')),
          OutlinedButton(
              onPressed: _saveNotes, child: const Text('حفظ الملاحظات')),
        ],
      ]),
    );
  }
}
