import 'dart:typed_data';

/// Bound allocation before decoding. Reject an incorrect reported length as well.
Future<Uint8List> readBoundedFile(Stream<List<int>> stream,
    {required int size,
    required int maxBytes,
    required bool Function() active}) async {
  if (size < 1 || size > maxBytes || !active()) {
    throw const FormatException('File limit');
  }
  final out = BytesBuilder(copy: true);
  var total = 0;
  await for (final chunk in stream) {
    if (!active() ||
        chunk.length > maxBytes - total ||
        chunk.length > size - total) {
      throw const FormatException('File changed or limit');
    }
    total += chunk.length;
    out.add(chunk);
  }
  if (!active() || total != size) throw const FormatException('File changed');
  return out.takeBytes();
}
