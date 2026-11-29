import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/home/home_shortcut_styles.dart';

void main() {
  const known = {'learning', 'planner', 'add_task'};

  test(
      'stored styles keep only known IDs, valid colours and labels of 1 to 20 characters',
      () {
    final clean = HomeShortcutStyles.normalize({
      'learning': {'label': '  تعلّم  ', 'color': 'blue'},
      'planner': {'label': 'x' * 21, 'color': 'pink'},
      'add_task': {'label': '', 'color': 'default'},
      'unknown': {'label': 'y', 'color': 'red'},
    }, known);
    expect(clean, {
      'learning': {'label': 'تعلّم', 'color': 'blue'}
    });
    expect(HomeShortcutStyles.normalize('not a map', known), isEmpty);
  });

  test('changing a style validates the input and leaves the source untouched',
      () {
    final source = <String, Map<String, String>>{
      'learning': {'label': 'تعلّم'}
    };
    final next = HomeShortcutStyles.withStyle(source, 'planner', known,
        label: 'تقويم', color: 'green');
    expect(next['planner'], {'label': 'تقويم', 'color': 'green'});
    expect(source.containsKey('planner'), isFalse);
    expect(
        () => HomeShortcutStyles.withStyle(source, 'absent', known, label: 'x'),
        throwsFormatException);
    expect(
        () => HomeShortcutStyles.withStyle(source, 'planner', known,
            label: 'x' * 21),
        throwsFormatException);
    expect(
        () => HomeShortcutStyles.withStyle(source, 'planner', known,
            color: 'pink'),
        throwsFormatException);
  });

  test('clearing the label and colour removes the stored style', () {
    final source = <String, Map<String, String>>{
      'learning': {'label': 'تعلّم', 'color': 'blue'}
    };
    final cleared = HomeShortcutStyles.withStyle(source, 'learning', known,
        label: '', color: 'default');
    expect(cleared.containsKey('learning'), isFalse);
  });

  test('the shown name falls back to the default name', () {
    final styles = <String, Map<String, String>>{
      'learning': {'label': 'تعلّم'}
    };
    expect(
        HomeShortcutStyles.displayName('learning', styles, 'المسارات والدروس'),
        'تعلّم');
    expect(HomeShortcutStyles.displayName('planner', styles, 'التقويم'),
        'التقويم');
  });

  test(
      'home settings keep the shortcut styles and the new action shortcut is known',
      () {
    expect(HomeHub.shortcutIds.contains('add_task'), isTrue);
    final settings = HomeHub.normalizeSettings({
      'shortcuts': ['learning', 'add_task'],
      'shortcutStyles': {
        'learning': {'label': 'تعلّم', 'color': 'blue'},
        'bogus': {'label': 'x'}
      },
    });
    expect(settings['shortcutStyles'], {
      'learning': {'label': 'تعلّم', 'color': 'blue'}
    });
    expect(settings['shortcuts'], ['learning', 'add_task']);
  });
}
