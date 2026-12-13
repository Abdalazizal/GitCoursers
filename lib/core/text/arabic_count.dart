/// Arabic number–noun agreement for counts shown to people:
/// 1 → «نظام فرعي واحد», 2 → «نظامان فرعيان», 3–10 → «5 أنظمة فرعية»,
/// 11–99 → «15 نظامًا فرعيًا», 100 → «100 نظام فرعي», 0 → «لا أنظمة فرعية».
String arabicCount(int n,
    {required String one,
    required String two,
    required String few,
    required String many,
    String? none}) {
  if (n == 0) return none ?? '0 $many';
  if (n == 1) return one;
  if (n == 2) return two;
  final hundreds = n % 100;
  if (hundreds >= 3 && hundreds <= 10) return '$n $few';
  // 100, 101, 102, 200…: the noun is singular («100 نظام فرعي»).
  if (hundreds <= 2) return '$n ${one.replaceAll(' واحد', '')}';
  return '$n $many';
}

/// «نظام فرعي» counted.
String subsystemsCount(int n) => arabicCount(n,
    one: 'نظام فرعي واحد',
    two: 'نظامان فرعيان',
    few: 'أنظمة فرعية',
    many: 'نظامًا فرعيًا',
    none: 'لا أنظمة فرعية');

/// «قسم رئيسي» counted.
String mainSectionsCount(int n) => arabicCount(n,
    one: 'قسم رئيسي واحد',
    two: 'قسمان رئيسيان',
    few: 'أقسام رئيسية',
    many: 'قسمًا رئيسيًا',
    none: 'لا أقسام رئيسية');
