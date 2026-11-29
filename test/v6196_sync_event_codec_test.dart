import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/sync_run_monitor.dart';
import 'package:smart_horizons_academy/core/knowledge/sync_run_event_codec.dart';

void main() {
  final event = SyncRunEvent(
      at: DateTime.utc(2026),
      status: 'interrupted',
      revision: 4,
      cloudWriteAttempted: true);
  test('bounded metadata survives roundtrip', () {
    final out =
        SyncRunEventCodec.decode(SyncRunEventCodec.encode([event])).single;
    expect(out.at, event.at);
    expect(out.revision, 4);
    expect(out.cloudWriteAttempted, true);
  });
  test('reject unknown status and arbitrary content', () {
    expect(
        () => SyncRunEventCodec.decodeEvent(
            {...SyncRunEventCodec.encodeEvent(event), 'status': 'secret'}),
        throwsFormatException);
    expect(
        () => SyncRunEventCodec.decodeEvent(
            {...SyncRunEventCodec.encodeEvent(event), 'markdown': 'private'}),
        throwsFormatException);
  });
  test('cap durable history', () {
    expect(() => SyncRunEventCodec.encode(List.filled(101, event)),
        throwsFormatException);
    expect(SyncRunEventCodec.decode(null), isEmpty);
  });
}
