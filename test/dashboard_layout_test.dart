import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/dashboard_layout.dart';

List<String> ids(List<Map<String, dynamic>> layout) =>
    [for (final s in layout) s['id'] as String];

void main() {
  test(
      'defaults list every section once, visible and full width, in the default order',
      () {
    final d = DashboardLayout.defaults();
    expect(d.length, 11);
    expect(ids(d).first, 'summary');
    expect(ids(d).last, 'recent');
    expect(
        d.every((s) => s['visible'] == true && s['width'] == 'full'), isTrue);
  });

  test(
      'normalize keeps stored order, drops unknown and repeated sections, and appends missing ones',
      () {
    final raw = [
      {'id': 'urgent', 'visible': false, 'width': 'half'},
      {'id': 'bogus'},
      {'id': 'urgent'},
      {'id': 'summary', 'width': 'half'}, // summary cannot be half width
    ];
    final out = DashboardLayout.normalize(raw);
    expect(out.length, 11);
    expect(ids(out).take(2).toList(), ['urgent', 'summary']);
    expect(out[0], {'id': 'urgent', 'visible': false, 'width': 'half'});
    expect(out[1]['width'], 'full');
    // The rest follow in default order: next, progress, week, resume, plan, upcoming, shortcuts, goals, recent.
    expect(ids(out).skip(2).toList(), [
      'next',
      'progress',
      'week',
      'resume',
      'plan',
      'upcoming',
      'shortcuts',
      'goals',
      'recent'
    ]);
  });

  test('move swaps neighbours and does nothing past either end', () {
    final base = DashboardLayout.defaults();
    expect(ids(DashboardLayout.move(base, 'next', -1)).take(3).toList(),
        ['next', 'summary', 'progress']);
    expect(ids(DashboardLayout.move(base, 'summary', -1)), ids(base));
    expect(ids(DashboardLayout.move(base, 'recent', 1)), ids(base));
    expect(
        () => DashboardLayout.move(base, 'missing', 1), throwsFormatException);
  });

  test('half width is refused for sections that are not allowed to be half',
      () {
    final base = DashboardLayout.defaults();
    expect(() => DashboardLayout.setWidth(base, 'summary', 'half'),
        throwsFormatException);
    final half = DashboardLayout.setWidth(base, 'progress', 'half');
    expect(half.firstWhere((s) => s['id'] == 'progress')['width'], 'half');
    expect(() => DashboardLayout.setWidth(base, 'progress', 'third'),
        throwsFormatException);
  });

  test('hidden sections are left out of the visible list', () {
    final hidden =
        DashboardLayout.setVisible(DashboardLayout.defaults(), 'goals', false);
    final shown = DashboardLayout.visibleOnly(hidden);
    expect(shown.length, 10);
    expect(ids(shown).contains('goals'), isFalse);
  });

  test(
      'encode then decode gives the same layout; unreadable stored data gives defaults',
      () {
    final changed = DashboardLayout.setWidth(
        DashboardLayout.move(DashboardLayout.defaults(), 'resume', -3),
        'resume',
        'half');
    final round = DashboardLayout.decode(DashboardLayout.encode(changed));
    expect(ids(round), ids(changed));
    expect(round.firstWhere((s) => s['id'] == 'resume')['width'], 'half');
    expect(ids(DashboardLayout.decode('not json')),
        ids(DashboardLayout.defaults()));
    expect(ids(DashboardLayout.decode(null)), ids(DashboardLayout.defaults()));
  });

  test('weekday names are full, Monday first, and seven in total', () {
    expect(DashboardLayout.weekdayNames.length, 7);
    expect(DashboardLayout.weekdayNames.first, 'الإثنين');
    expect(DashboardLayout.weekdayNames.last, 'الأحد');
  });
}
