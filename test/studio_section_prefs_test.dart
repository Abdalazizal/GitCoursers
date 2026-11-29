import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/studio_section_prefs.dart';

void main() {
  test('defaults are the documented starting point', () {
    const d = StudioSectionPrefs.defaults;
    expect([d.sort, d.state, d.showArchived, d.expandItems, d.density],
        ['order', 'all', false, false, 'comfortable']);
  });

  test('unreadable or non-map input yields no settings', () {
    expect(StudioSectionPrefsStore.decode(null), isEmpty);
    expect(StudioSectionPrefsStore.decode('   '), isEmpty);
    expect(StudioSectionPrefsStore.decode('{not json'), isEmpty);
    expect(StudioSectionPrefsStore.decode('[]'), isEmpty);
  });

  test(
      'decode keeps known types, drops unknown ones, and normalises bad values',
      () {
    final raw =
        '{"field":{"sort":"title","state":"published","showArchived":true,'
        '"expandItems":true,"density":"compact"},'
        '"bogus":{"sort":"title"},'
        '"track":{"sort":"nope","state":"weird","density":"huge","showArchived":"yes"}}';
    final prefs = StudioSectionPrefsStore.decode(raw);
    expect(prefs.keys.toSet(), {'field', 'track'});
    expect(
        prefs['field'],
        const StudioSectionPrefs(
            sort: 'title',
            state: 'published',
            showArchived: true,
            expandItems: true,
            density: 'compact'));
    // Every invalid value falls back to its default; a string is not a true flag.
    expect(prefs['track'], StudioSectionPrefs.defaults);
  });

  test('encode then decode round-trips valid settings', () {
    const value = StudioSectionPrefs(
        sort: 'updated', state: 'approved', expandItems: true);
    final back = StudioSectionPrefsStore.decode(
        StudioSectionPrefsStore.encode({'discipline': value}));
    expect(back['discipline'], value);
    expect(back.length, 1);
  });

  test('encode writes only known types and normalises before writing', () {
    final encoded = StudioSectionPrefsStore.encode({
      'bogus': const StudioSectionPrefs(sort: 'title'),
      'track': const StudioSectionPrefs(sort: 'nope', density: 'huge'),
    });
    final back = StudioSectionPrefsStore.decode(encoded);
    expect(back.keys.toList(), ['track']);
    expect(back['track']!.sort, 'order');
    expect(back['track']!.density, 'comfortable');
  });

  test('missing type gets defaults and copyWith changes one field only', () {
    final prefs = <String, StudioSectionPrefs>{};
    expect(StudioSectionPrefsStore.forType(prefs, 'field'),
        StudioSectionPrefs.defaults);
    final changed = StudioSectionPrefs.defaults.copyWith(density: 'compact');
    expect(changed.density, 'compact');
    expect(changed.sort, 'order');
    expect(changed == StudioSectionPrefs.defaults, isFalse);
  });
}
