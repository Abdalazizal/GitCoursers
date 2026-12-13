import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/text/arabic_count.dart';

void main() {
  test('subsystem counts agree with the number in Arabic', () {
    expect(subsystemsCount(0), 'لا أنظمة فرعية');
    expect(subsystemsCount(1), 'نظام فرعي واحد');
    expect(subsystemsCount(2), 'نظامان فرعيان');
    expect(subsystemsCount(3), '3 أنظمة فرعية');
    expect(subsystemsCount(8), '8 أنظمة فرعية');
    expect(subsystemsCount(10), '10 أنظمة فرعية');
    expect(subsystemsCount(11), '11 نظامًا فرعيًا');
    expect(subsystemsCount(99), '99 نظامًا فرعيًا');
    expect(subsystemsCount(100), '100 نظام فرعي');
    expect(subsystemsCount(103), '103 أنظمة فرعية');
    expect(subsystemsCount(270), '270 نظامًا فرعيًا');
    expect(mainSectionsCount(6), '6 أقسام رئيسية');
    expect(mainSectionsCount(12), '12 قسمًا رئيسيًا');
  });
}
