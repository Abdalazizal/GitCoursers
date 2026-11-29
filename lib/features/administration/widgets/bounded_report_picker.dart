import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import '../../../core/files/bounded_file_stream.dart';

/// No fallback to withData: unsupported platforms fail explicitly instead of preloading.
Future<List<Uint8List>?> pickBoundedReports(
    {required int maxBytes,
    int maxFiles = 1,
    required bool Function() active}) async {
  final selected = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
      allowMultiple: maxFiles > 1,
      withData: false,
      withReadStream: true);
  if (selected == null || !active()) return null;
  if (selected.files.isEmpty ||
      selected.files.length > maxFiles ||
      selected.files.any(
          (f) => f.size < 1 || f.size > maxBytes || f.readStream == null)) {
    throw const FormatException('Report limit or stream unavailable');
  }
  final result = <Uint8List>[];
  for (final f in selected.files) {
    result.add(await readBoundedFile(f.readStream!,
        size: f.size, maxBytes: maxBytes, active: active));
  }
  return result;
}
