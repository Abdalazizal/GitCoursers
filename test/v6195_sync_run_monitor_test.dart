import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/sync_run_monitor.dart';

void main() {
  final time = DateTime.utc(2026);
  test('only latest 20 events for each account', () {
    final m = SyncRunMonitor();
    for (var i = 0; i < 24; i++) {
      m.record('a', SyncRunEvent(at: time, status: 'success', revision: i));
    }
    expect(m.events('a').length, 20);
    expect(m.events('a').first.revision, 23);
    expect(m.events('b'), isEmpty);
    m.dispose();
  });
  test('account eviction and explicit clear', () {
    final m = SyncRunMonitor();
    for (var i = 0; i < 9; i++) {
      m.record('$i', SyncRunEvent(at: time, status: 'started'));
    }
    expect(m.events('0'), isEmpty);
    expect(m.events('8'), hasLength(1));
    m.clear('8');
    expect(m.events('8'), isEmpty);
    m.dispose();
  });
}
