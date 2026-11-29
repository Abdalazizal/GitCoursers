import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/files/bounded_file_stream.dart';

void main() {
  test('reads exact size across chunks', () async {
    expect(
        await readBoundedFile(
            Stream.fromIterable([
              [1, 2],
              [3]
            ]),
            size: 3,
            maxBytes: 3,
            active: () => true),
        [1, 2, 3]);
  });
  test('rejects advertised length beyond limit', () async {
    await expectLater(
        readBoundedFile(const Stream.empty(),
            size: 4, maxBytes: 3, active: () => true),
        throwsFormatException);
  });
  test('rejects oversized chunk', () async {
    await expectLater(
        readBoundedFile(
            Stream.fromIterable([
              [1, 2, 3]
            ]),
            size: 2,
            maxBytes: 3,
            active: () => true),
        throwsFormatException);
  });
  test('rejects truncated stream', () async {
    await expectLater(
        readBoundedFile(
            Stream.fromIterable([
              [1]
            ]),
            size: 2,
            maxBytes: 3,
            active: () => true),
        throwsFormatException);
  });
  test('checks active lease after each chunk', () async {
    var calls = 0;
    await expectLater(
        readBoundedFile(
            Stream.fromIterable([
              [1],
              [2]
            ]),
            size: 2,
            maxBytes: 3,
            active: () => ++calls < 3),
        throwsFormatException);
  });
}
