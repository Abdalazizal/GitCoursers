import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_arabic.dart';

void main() {
  test('an isolated letter takes its isolated form', () {
    expect(ArabicShaper.shape('ب'), [0xFE8F]);
  });

  test('two joining letters take the initial and the final form', () {
    expect(ArabicShaper.shape('بب'), [0xFE91, 0xFE90]);
  });

  test('lam with alef becomes the ligature', () {
    expect(ArabicShaper.shape('لا'), [0xFEFB]);
  });

  test('a right-joining letter breaks the join to the next letter', () {
    // م initial, ر final (ر joins only to the right), ح initial, ب medial, ا final.
    expect(
        ArabicShaper.shape('مرحبا'), [0xFEE3, 0xFEAE, 0xFEA3, 0xFE92, 0xFE8E]);
  });

  test('harakat are kept and do not change the joins', () {
    expect(ArabicShaper.shape('بَ'), [0xFE8F, 0x064E]);
    expect(ArabicShaper.isMark(0x064E), isTrue);
    expect(ArabicShaper.isMark(0x0628), isFalse);
  });

  test(
      'a mixed line is ordered for left-to-right drawing, Latin and digits keep their order',
      () {
    final tokens = ArabicShaper.visualTokens('مرحبا 2026 abc');
    expect(tokens, [
      (text: ' 2026 abc', arabic: false),
      (
        text: String.fromCharCodes([0xFE8E, 0xFE92, 0xFEA3, 0xFEAE, 0xFEE3]),
        arabic: true
      ),
    ]);
  });

  test('an empty line gives no tokens', () {
    expect(ArabicShaper.visualTokens(''), isEmpty);
  });
}
