import 'dart:js_interop';
import 'package:web/web.dart' as web;
import 'package:file_picker/file_picker.dart';
import 'package:video_player/video_player.dart';

final _urls = <VideoPlayerController, String>{};
Future<VideoPlayerController> createMediaController(PlatformFile file) async {
  final bytes = file.bytes;
  if (bytes == null) throw StateError('تعذر قراءة ملف الوسائط');
  final extension = file.extension?.toLowerCase() ?? '';
  final mime = switch (extension) {
    'mp3' => 'audio/mpeg',
    'wav' => 'audio/wav',
    'm4a' => 'audio/mp4',
    'ogg' => 'audio/ogg',
    'mp4' => 'video/mp4',
    'mov' => 'video/quicktime',
    'webm' => 'video/webm',
    _ => 'application/octet-stream',
  };
  // Convert the typed Dart bytes into the browser's Uint8Array without
  // using the deprecated dart:html library. Each controller owns exactly
  // one object URL until the caller releases its media source.
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime));
  final url = web.URL.createObjectURL(blob);
  try {
    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    _urls[controller] = url;
    return controller;
  } catch (_) {
    // A controller-construction failure must not leak an object URL.
    web.URL.revokeObjectURL(url);
    rethrow;
  }
}

void releaseMediaSource(VideoPlayerController? controller) {
  final url = _urls.remove(controller);
  if (url != null) web.URL.revokeObjectURL(url);
}
