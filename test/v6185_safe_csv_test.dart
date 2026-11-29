import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/export/safe_csv.dart';

void main() {
  test(
      'formula and control prefixes are escaped without deleting original input',
      () {
    for (final value in [
      '=1+1',
      ' +2',
      '\tformula',
      '\rtext',
      '\ntext',
      '\ufeff@x',
      '\u200b=1',
      '＝1',
      '-2'
    ]) {
      expect(SafeCsv.cell(value), '"\'$value"');
    }
  });
  test('Arabic, quotes, commas, numeric cells and single-line mode', () {
    expect(SafeCsv.cell('أكاديمية'), '"أكاديمية"');
    expect(SafeCsv.cell('a,"b"'), '"a,""b"""');
    expect(SafeCsv.cell(15), '"15"');
    expect(SafeCsv.cell(null), '""');
    expect(SafeCsv.cell('a\nb', singleLine: true), '"a b"');
  });
}
