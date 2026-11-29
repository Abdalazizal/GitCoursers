import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/studio_media_library.dart';

void main() {
  test('MP4 requires compatible brand and bounded ftyp box', () {
    final mp4 = Uint8List.fromList([
      0,
      0,
      0,
      16,
      0x66,
      0x74,
      0x79,
      0x70,
      0x69,
      0x73,
      0x6f,
      0x6d,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
      8,
      0x6d,
      0x64,
      0x61,
      0x74,
    ]);
    expect(StudioMediaLibrary.mime(mp4), 'video/mp4');
    final forged = Uint8List.fromList(mp4);
    forged[8] = 0x65;
    expect(StudioMediaLibrary.mime(forged), isNull);
    final oversized = Uint8List.fromList(mp4);
    oversized[3] = 120;
    expect(StudioMediaLibrary.mime(oversized), isNull);
  });
  test('WAV validates little-endian RIFF length and format marker', () {
    final wav = Uint8List(44);
    wav.setRange(0, 4, [82, 73, 70, 70]);
    wav[4] = 36;
    wav.setRange(8, 12, [87, 65, 86, 69]);
    wav.setRange(12, 16, [102, 109, 116, 32]);
    expect(StudioMediaLibrary.mime(wav), 'audio/wav');
    wav[4] = 37;
    expect(StudioMediaLibrary.mime(wav), isNull);
  });
  test('arbitrary binary with ftyp token is rejected', () {
    final bytes = Uint8List.fromList([
      0,
      0,
      0,
      20,
      102,
      116,
      121,
      112,
      88,
      88,
      88,
      88,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
    ]);
    expect(StudioMediaLibrary.mime(bytes), isNull);
  });
}
