import 'dart:async';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:video_player/video_player.dart';
import 'package:flutter/services.dart';
import '../../../core/cloud/studio_remote_media.dart';

/// Auth-gated media card. Doesn't retain a download token in saved settings.
/// Playback is opt-in and needs network. Includes explicit pause and cleanup.
class StudioRemoteMediaPlayer extends StatefulWidget {
  const StudioRemoteMediaPlayer(
      {super.key, required this.assetId, this.alt = ''});
  final String assetId;
  final String alt;
  @override
  State<StudioRemoteMediaPlayer> createState() =>
      _StudioRemoteMediaPlayerState();
}

class _StudioRemoteMediaPlayerState extends State<StudioRemoteMediaPlayer> {
  StudioRemoteMediaItem? _item;
  Uri? _url;
  AudioPlayer? _audio;
  VideoPlayerController? _video;
  String? _error;
  bool _loading = false;
  bool _playing = false;

  @override
  void didUpdateWidget(covariant StudioRemoteMediaPlayer old) {
    super.didUpdateWidget(old);
    if (old.assetId != widget.assetId) _clear();
  }

  void _clear() {
    _audio?.dispose();
    _audio = null;
    _video?.dispose();
    _video = null;
    _item = null;
    _url = null;
    _error = null;
    _playing = false;
    _loading = false;
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  Future<void> _open() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repository = StudioRemoteMedia();
      final item = await repository.get(widget.assetId);
      final url = await repository.playbackUri(widget.assetId);
      if (!mounted) return;
      if (item.mime == 'video/mp4') {
        final player = VideoPlayerController.networkUrl(url);
        try {
          await player.initialize();
        } catch (_) {
          await player.dispose();
          rethrow;
        }
        if (!mounted) {
          await player.dispose();
          return;
        }
        _video = player;
      } else if (item.mime.startsWith('audio/')) {
        final player = AudioPlayer();
        try {
          await player.setUrl(url.toString());
        } catch (_) {
          await player.dispose();
          rethrow;
        }
        if (!mounted) {
          await player.dispose();
          return;
        }
        _audio = player;
      }
      setState(() {
        _item = item;
        _url = url;
      });
    } catch (_) {
      if (mounted) {
        setState(
            () => _error = 'تعذر فتح الوسيط: تحقق من الشبكة وصلاحيات الحساب.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle() async {
    if (_video != null) {
      if (_video!.value.isPlaying) {
        await _video!.pause();
      } else {
        await _video!.play();
      }
      if (mounted) setState(() => _playing = _video!.value.isPlaying);
    } else if (_audio != null) {
      if (_playing) {
        await _audio!.pause();
      } else {
        unawaited(_audio!.play());
      }
      if (mounted) setState(() => _playing = !_playing);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!StudioRemoteMedia.validId(widget.assetId)) {
      return const Text('لم يُربط مكون الوسائط بملف صالح.');
    }
    if (_error != null) {
      return Column(mainAxisSize: MainAxisSize.min, children: [
        Text(_error!),
        TextButton(onPressed: _open, child: const Text('إعادة المحاولة'))
      ]);
    }
    if (_url == null) {
      return OutlinedButton.icon(
          onPressed: _loading ? null : _open,
          icon: const Icon(Icons.play_circle_outline),
          label: Text(
              _loading ? 'جارٍ تحميل الوسيط…' : 'فتح الوسيط عبر اتصال آمن'));
    }
    if (_item!.mime.startsWith('image/')) {
      return Semantics(
          image: true,
          label: widget.alt.isEmpty ? _item!.name : widget.alt,
          child: Image.network(_url.toString(),
              height: 200,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const Text('تعذر عرض الصورة')));
    }
    if (_video != null) {
      return Column(mainAxisSize: MainAxisSize.min, children: [
        AspectRatio(
            aspectRatio: _video!.value.aspectRatio,
            child: VideoPlayer(_video!)),
        TextButton.icon(
            onPressed: _toggle,
            icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
            label: Text(_playing ? 'إيقاف الفيديو مؤقتًا' : 'تشغيل الفيديو')),
      ]);
    }
    if (_audio != null) {
      return Column(mainAxisSize: MainAxisSize.min, children: [
        Text(_item!.name),
        TextButton.icon(
            onPressed: _toggle,
            icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
            label: Text(_playing ? 'إيقاف الصوت مؤقتًا' : 'تشغيل الصوت')),
      ]);
    }
    return OutlinedButton.icon(
        icon: const Icon(Icons.picture_as_pdf_outlined),
        label: const Text('نسخ رابط PDF مؤقت لفتحه في المتصفح'),
        onPressed: () =>
            Clipboard.setData(ClipboardData(text: _url.toString())).then((_) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text(
                        'الرابط يحمل صلاحية وصول: لا تشاركه مع أشخاص آخرين.')));
              }
            }));
  }
}
