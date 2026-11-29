import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/studio_free_canvas.dart';

void main() {
  final cards = <Map<String, dynamic>>[
    {'id': 'dc_1', 'title': 'Editable', 'locked': false, 'desktopSpan': 3},
    {'id': 'dc_2', 'title': 'Locked', 'locked': true, 'desktopSpan': 3},
  ];
  test('locked stored anchor wins over earlier editable overlap', () {
    final raw = {
      'desktop': {
        'enabled': true,
        'tiles': {
          'dc_1': {'x': 0, 'y': 0, 'w': 3, 'h': 2},
          'dc_2': {'x': 0, 'y': 0, 'w': 3, 'h': 2},
        }
      }
    };
    final positions = StudioFreeCanvas.resolved(cards, raw, 'desktop');
    expect(positions['dc_2']!['x'], 0);
    expect(positions['dc_2']!['y'], 0);
    expect(positions['dc_1']!['x'] != 0 || positions['dc_1']!['y'] != 0, true);
  });
  test('locked cards cannot move or resize', () {
    final raw = {
      'desktop': {'enabled': true}
    };
    expect(StudioFreeCanvas.canChange(raw, cards, 'desktop', 'dc_2', dx: 1),
        false);
    // On the 12-column grid dc_1 resolves to x=6,w=6: it already touches the
    // edge, so moving right is refused; moving down is a legal change.
    expect(StudioFreeCanvas.canChange(raw, cards, 'desktop', 'dc_1', dx: 1),
        false);
    expect(
        StudioFreeCanvas.canChange(raw, cards, 'desktop', 'dc_1', dy: 1), true);
    expect(StudioFreeCanvas.canChange(raw, cards, 'desktop', 'dc_1', dx: -1),
        false);
  });
  test('viewport isolation when editing free canvas', () {
    final raw = StudioFreeCanvas.normalize(null);
    final updated =
        StudioFreeCanvas.change(raw, cards, 'desktop', 'dc_1', dy: 3);
    expect(updated['phone'], raw['phone']);
    expect(updated['tablet'], raw['tablet']);
  });
}
