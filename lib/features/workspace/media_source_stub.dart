import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:video_player/video_player.dart';

Future<VideoPlayerController> createMediaController(PlatformFile file) async {
  if (file.path == null) {
    throw UnsupportedError('مسار الملف غير متاح على هذا الجهاز');
  }
  return VideoPlayerController.file(File(file.path!));
}

void releaseMediaSource(VideoPlayerController? controller) {}
