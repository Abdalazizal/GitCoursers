import 'assistant_command.dart';

/// Understands short Arabic commands on the device: what to do (intent) and
/// its details (title, day, time, duration, repetition, reminder). Rules only,
/// no network: the same sentence always gives the same result, so every
/// branch is covered by tests. Whatever is understood is shown to the user
/// for confirmation before anything is saved.
class ArabicCommandParser {
  const ArabicCommandParser._();

  static final _marks = RegExp('[ؐ-ًؚ-ٰٟۖ-ۭـ]');

  /// Arabic spelling variants folded together for matching only; titles keep
  /// the user's original spelling.
  static String normalize(String input) {
    final out = StringBuffer();
    for (final r in input.toLowerCase().replaceAll(_marks, '').runes) {
      if (r >= 0x0660 && r <= 0x0669) {
        out.writeCharCode(0x30 + r - 0x0660);
      } else if (r >= 0x06F0 && r <= 0x06F9) {
        out.writeCharCode(0x30 + r - 0x06F0);
      } else if (r == 0x0623 || r == 0x0625 || r == 0x0622 || r == 0x0671) {
        out.write('ا');
      } else if (r == 0x0649 || r == 0x0626) {
        out.write('ي');
      } else if (r == 0x0629) {
        out.write('ه');
      } else if (r == 0x0624) {
        out.write('و');
      } else {
        out.writeCharCode(r);
      }
    }
    return out.toString();
  }

  static AssistantCommand parse(String text, {required DateTime now}) =>
      _Parse(text, now).run();

  /// Reminder offsets the calendar accepts, nearest first.
  static int snapReminder(int minutes) {
    const allowed = [0, 5, 15, 30, 60, 1440];
    var best = allowed.first;
    for (final a in allowed) {
      if ((a - minutes).abs() <= (best - minutes).abs()) best = a;
    }
    return best;
  }
}

class _Tok {
  _Tok(this.raw, this.n, this.start);
  final String raw;
  final String n;
  final int start;
  bool used = false;
}

class _Parse {
  _Parse(this.text, this.now) {
    for (final m in RegExp(r'\S+').allMatches(text)) {
      final raw = m.group(0)!;
      final n = ArabicCommandParser.normalize(raw).replaceAll(_edges, '');
      if (n.isEmpty) continue;
      toks.add(_Tok(raw, n, m.start));
    }
  }

  final String text;
  final DateTime now;
  final toks = <_Tok>[];
  static final _edges = RegExp(r'^[\s،,.!?؟؛;"«»()\[\]{}…\-_*]+|'
      r'[\s،,.!?؟؛;:"«»()\[\]{}…\-_*]+$');

  DateTime get today => DateTime(now.year, now.month, now.day);

  // ---- vocabulary (normalized spelling) ----
  static const _fillers = {
    'لو', 'سمحت', 'سمحتي', 'من', 'فضلك', 'ممكن', 'رجاء', 'رجاءا', 'الرجاء', //
    'فضلا', 'يا', 'مساعد', 'مساعدي', 'ابغاك', 'ابيك', 'اريدك', 'ودي', 'بدي',
    'حاب', 'ممكنك', 'هل', 'يمكنك', 'تقدر', 'تكرما', 'عايز', 'عاوز', 'لطفا',
    'please', 'اسمع', 'اريد', 'ابي', 'ابغى', 'ابغا', 'ابا', 'انا', 'ان', 'بس',
    'طيب', 'اوكي', 'تمام', 'الان', 'حاليا', 'لو سمحت'
  };
  static const _suffixes = {'', 'لي', 'ها', 'ه', 'لنا', 'ي', 'وا', 'هم'};
  static const _addV = {
    'اضف', 'اضيف', 'اضافه', 'ضيف', 'ضف', 'حط', 'حطي', 'سجل', 'انشي', //
    'انشا', 'اعمل', 'سوي', 'جدول', 'خطط', 'ضع', 'احجز', 'رتب', 'زيد', 'نزل',
    'دخل', 'خل', 'خلي', 'ابرمج', 'برمج', 'اكتب'
  };
  static const _remindV = {'ذكرني', 'نبهني', 'ذكرنا', 'فكرني', 'نبهنا', 'ذكر'};
  static const _haveV = {'عندي', 'لدي', 'عندنا', 'لدينا', 'علي', 'عليا'};
  static const _completeV = {
    'انجزت', 'خلصت', 'انهيت', 'اكملت', 'اتممت', 'انتهيت', 'سويت', 'حليت', //
    'خلصنا', 'انجزنا', 'انتهينا', 'تم', 'علم', 'اعتبر', 'اشر', 'سجلت', 'ذاكرت',
    'راجعت', 'قريت', 'قرات', 'كملت'
  };
  static const _deleteV = {
    'احذف',
    'امسح',
    'شيل',
    'ازل',
    'الغ',
    'الغي',
    'الغاء',
    'كنسل',
    'حذف',
    'ازيل'
  };
  static const _moveV = {
    'اجل', 'اخر', 'ادفع', 'انقل', 'حول', 'غير', 'عدل', 'بدل', 'قدم', 'اخري', //
    'تاجيل', 'نقل', 'رحل'
  };
  static const _searchV = {
    'ابحث',
    'دور',
    'فتش',
    'بحث',
    'ابحثي',
    'اين',
    'وين',
    'فين',
    'دورلي'
  };
  static const _navV = {
    'افتح', 'افتحي', 'اذهب', 'انتقل', 'روح', 'ودني', 'وديني', 'خذني', 'اعرض', //
    'اظهر', 'وريني', 'ورني', 'ادخل', 'انتقلي', 'اعرضي', 'افتحلي', 'رحني', 'شغل'
  };
  static const _startV = {
    'ابدا', 'ابدء', 'بدء', 'شغل', 'فعل', 'ابدي', 'نبدا', 'خلنا', 'خليني', //
    'ابي', 'ابغى', 'اريد', 'جلسه', 'تركيز', 'ابدالي', 'اطلق'
  };
  static const _noteNouns = {
    'ملاحظه',
    'ملاحظات',
    'ملاحظتي',
    'فكره',
    'ملخص',
    'مذكره',
    'خاطره',
    'نوت'
  };
  static const _goalNouns = {'هدف', 'هدفي', 'الهدف', 'هدفا', 'اهدافي', 'هدفنا'};
  static const _focusNouns = {
    'تركيز', 'التركيز', 'بومودورو', 'موقت', 'الموقت', 'ركز', 'تركيزي', //
    'اركز', 'نركز'
  };
  static const _taskNouns = {
    'مهمه', 'المهمه', 'مهام', 'مهمات', 'واجب', 'الواجب', 'مذاكره', 'مراجعه', //
    'قراءه', 'تمرين', 'دراسه', 'حل', 'المذاكره', 'المراجعه'
  };
  static const _eventTypes = <String, String>{
    'موعد': 'meeting', 'الموعد': 'meeting', 'مواعيد': 'meeting', //
    'اجتماع': 'meeting', 'الاجتماع': 'meeting', 'لقاء': 'meeting',
    'اللقاء': 'meeting', 'مقابله': 'meeting', 'المقابله': 'meeting',
    'ميتنج': 'meeting', 'زياره': 'meeting', 'ندوه': 'meeting',
    'ورشه': 'meeting', 'موتمر': 'meeting', 'دكتور': 'meeting',
    'الدكتور': 'meeting', 'مناقشه': 'project', 'المناقشه': 'project',
    'اختبار': 'exam', 'الاختبار': 'exam', 'امتحان': 'exam',
    'الامتحان': 'exam', 'اختبارات': 'exam', 'كويز': 'exam',
    'الكويز': 'exam', 'اختباري': 'exam', 'امتحاني': 'exam',
    'مشروع': 'project', 'المشروع': 'project', 'تسليم': 'project',
    'محاضره': 'study', 'المحاضره': 'study', 'حصه': 'study', 'الحصه': 'study',
  };
  static const _studyWords = {
    'مذاكره',
    'مراجعه',
    'دراسه',
    'درس',
    'المذاكره',
    'المراجعه'
  };
  static const _briefing = [
    'ماذا عندي', 'ماذا لدي', 'وش عندي', 'ايش عندي', 'شو عندي', 'ايش وراي', //
    'وش وراي', 'ماذا ورايي', 'ماذا علي', 'ايش علي', 'وش علي', 'مهامي',
    'مهماتي', 'مواعيدي', 'جدولي', 'برنامجي', 'خطتي', 'لخص يومي',
    'ملخص يومي', 'ملخص اليوم', 'لخص لي', 'ماذا تبقى', 'ايش باقي', 'وش باقي',
    'ماذا بقي', 'متاخر', 'المتاخر', 'المتاخره', 'متاخره', 'المتاخرات',
    'متاخرات', 'ماذا فاتني', 'وش فاتني',
    'كيف يومي', 'يومي', 'صباح الخير', 'مساء الخير', 'ما خطتي', 'ما مهامي',
    'كم مهمه', 'هل عندي', 'هل لدي', 'وش اسوي', 'ايش اسوي', 'ماذا افعل',
    'ماذا اذاكر', 'ايش اذاكر', 'وش اذاكر', 'بماذا ابدا', 'ابدا بايش'
  ];
  static const _help = [
    'ماذا تستطيع', 'ماذا تقدر', 'وش تقدر', 'ايش تقدر', 'شو بتقدر', //
    'شو تقدر', 'كيف استخدمك', 'ماذا يمكنك', 'ما الذي تستطيع', 'ماذا تفعل',
    'ايش تسوي', 'وش تسوي', 'الاوامر', 'اوامر', 'help', 'امثله', 'من انت',
    'مين انت', 'وش انت', 'ايش انت', 'كيف اكلمك', 'ماذا اقول'
  ];
  static const _sensitive = {
    'درجه', 'درجات', 'الدرجه', 'الدرجات', 'درجتي', 'علامه', 'علامات', //
    'العلامه', 'العلامات', 'علامتي', 'صلاحيه', 'صلاحيات', 'الصلاحيه',
    'الصلاحيات', 'صلاحياتي', 'الرتبه', 'المستخدم', 'المستخدمين', 'باسورد',
    'المرور', 'السر', 'الحساب', 'حساب', 'النتيجه', 'النتايج', 'رصد'
  };
  static const _changeV = {
    'غير', 'عدل', 'ارفع', 'زود', 'نزل', 'اعط', 'اعطي', 'امنح', 'اسحب', //
    'احذف', 'امسح', 'اضف', 'ضع', 'حط', 'سجل', 'اجعل', 'خل', 'خلي', 'رقي',
    'ارصد', 'رصد', 'صحح', 'بدل', 'اعد', 'امنع', 'احظر', 'الغ'
  };
  static const _themeDark = {
    'ليلي',
    'الليلي',
    'داكن',
    'الداكن',
    'مظلم',
    'المظلم',
    'دارك'
  };
  static const _themeLight = {
    'فاتح',
    'الفاتح',
    'نهاري',
    'النهاري',
    'لايت',
    'فاتحه',
    'الفاتحه'
  };
  static const _themeSystem = {'النظام', 'تلقائي', 'التلقائي', 'الجهاز'};
  static const _themeV = {
    'فعل', 'شغل', 'غير', 'اجعل', 'حول', 'خل', 'خلي', 'اطفي', 'طفي', 'اقفل', //
    'الغ', 'اوقف', 'عطل', 'بدل', 'ابي', 'ابغى', 'اريد', 'الوضع', 'وضع', 'ثيم',
    'المظهر', 'فعلي', 'حولي', 'اقلب'
  };
  static const _themeOff = {'اطفي', 'طفي', 'اقفل', 'الغ', 'اوقف', 'عطل'};
  static const _textNouns = {
    'الخط',
    'الخطوط',
    'النص',
    'النصوص',
    'الكتابه',
    'الحروف',
    'خط'
  };
  static const _bigger = {'كبر', 'كبري', 'زود', 'زد', 'اكبر', 'عظم', 'كبرلي'};
  static const _smaller = {'صغر', 'صغري', 'قلل', 'اصغر', 'نقص', 'صغرلي'};
  static const _preps = {
    'في', 'يوم', 'على', 'علي', 'الى', 'الي', 'حتى', 'لمده', 'مده', 'مدتها', //
    'بمده', 'بتاريخ', 'تاريخ', 'عند', 'ب', 'و', 'لغايه', 'لين', 'من',
    'تاريخه', 'موعدها', 'موعده', 'وقتها', 'وقته', 'الموافق'
  };
  static const _numbers = <String, int>{
    'صفر': 0, 'واحد': 1, 'واحده': 1, 'وحده': 1, 'اثنين': 2, 'اثنان': 2, //
    'اثنتين': 2, 'ثنتين': 2, 'اتنين': 2, 'ثلاث': 3, 'ثلاثه': 3, 'تلاته': 3,
    'تلات': 3, 'اربع': 4, 'اربعه': 4, 'خمس': 5, 'خمسه': 5, 'ست': 6,
    'سته': 6, 'سبع': 7, 'سبعه': 7, 'ثمان': 8, 'ثماني': 8, 'ثمانيه': 8,
    'ثمنيه': 8, 'تمنيه': 8, 'تسع': 9, 'تسعه': 9, 'عشر': 10, 'عشره': 10,
    'احدعش': 11, 'حداش': 11, 'احداش': 11, 'احدعشر': 11, 'اطنعش': 12,
    'اثنعش': 12, 'اتناشر': 12, 'اثناعشر': 12, 'اثنعشر': 12, 'عشرين': 20,
    'ثلاثين': 30, 'تلاتين': 30, 'اربعين': 40, 'خمسين': 50, 'ستين': 60,
    'سبعين': 70, 'ثمانين': 80, 'تسعين': 90, 'مايه': 100, 'ميه': 100,
    'مييه': 100, 'ميتين': 200, 'مايتين': 200, 'ثلاثمايه': 300,
    'خمسمايه': 500, 'الف': 1000
  };
  static const _weekdays = <String, int>{
    'الاثنين': 1, 'الاتنين': 1, 'الثلاثاء': 2, 'الثلاثا': 2, 'الثلوث': 2, //
    'التلات': 2, 'الاربعاء': 3, 'الاربعا': 3, 'الربوع': 3, 'الخميس': 4,
    'الجمعه': 5, 'السبت': 6, 'الاحد': 7, 'الحد': 7
  };
  static const _bareWeekdays = <String, int>{
    'اثنين': 1, 'اثنان': 1, 'ثلاثاء': 2, 'اربعاء': 3, 'خميس': 4, 'جمعه': 5, //
    'سبت': 6, 'احد': 7
  };
  static const _months = <String, int>{
    'يناير': 1, 'جانفي': 1, 'فبراير': 2, 'فيفري': 2, 'مارس': 3, 'ابريل': 4, //
    'افريل': 4, 'مايو': 5, 'ماي': 5, 'يونيو': 6, 'يونيه': 6, 'جوان': 6,
    'يوليو': 7, 'يوليه': 7, 'جويليه': 7, 'اغسطس': 8, 'اوت': 8, 'سبتمبر': 9,
    'اكتوبر': 10, 'نوفمبر': 11, 'ديسمبر': 12, 'شباط': 2, 'اذار': 3,
    'نيسان': 4, 'ايار': 5, 'حزيران': 6, 'تموز': 7, 'ايلول': 9
  };
  static const _next = {
    'القادم',
    'الجاي',
    'المقبل',
    'الياي',
    'الاتي',
    'الجاييه'
  };
  static const _tomorrow = {
    'بكره',
    'بكرا',
    'غدا',
    'الغد',
    'باكر',
    'بكري',
    'غدوه',
    'بكرة'
  };
  static const _amMarks = {
    'صباحا', 'صباح', 'الصبح', 'الصباح', 'صبحا', 'ص', 'الفجر', 'فجرا', 'am', //
    'بالصباح', 'صبح'
  };
  static const _noonMarks = {'ظهرا', 'الظهر', 'ظهر', 'الظهريه', 'بالظهر'};
  static const _pmMarks = {
    'عصرا', 'العصر', 'عصر', 'مساء', 'المساء', 'مساءا', 'م', 'pm', 'المغرب', //
    'مغربا', 'بالمساء', 'العشاء', 'عشاء', 'بالليل', 'الليل', 'ليلا', 'ليل',
    'بالعصر', 'بالمغرب', 'العصريه', 'بالعشاء'
  };
  static const _nightMarks = {'بالليل', 'الليل', 'ليلا', 'ليل'};
  static const _alone = <String, int>{
    'الفجر': 5 * 60, 'الصبح': 9 * 60, 'الصباح': 9 * 60, 'صباحا': 9 * 60, //
    'الظهر': 12 * 60, 'ظهرا': 12 * 60, 'العصر': 16 * 60, 'عصرا': 16 * 60,
    'العصريه': 16 * 60, 'المغرب': 18 * 60, 'العشاء': 20 * 60,
    'بالليل': 21 * 60, 'ليلا': 21 * 60, 'الليله': 21 * 60, 'المسا': 19 * 60,
    'مساء': 19 * 60, 'المساء': 19 * 60
  };
  static const _urgent = {
    'عاجل',
    'عاجله',
    'ضروري',
    'ضروريه',
    'مستعجل',
    'مستعجله',
    'طارئ',
    'طاري'
  };
  static const _reasonWords = {
    'لان', 'لانه', 'لانني', 'لاني', 'بسبب', 'عشان', 'علشان', 'كون', 'لانها', //
    'والسبب', 'السبب'
  };

  // ---- small helpers ----
  String n(int i) => i >= 0 && i < toks.length ? toks[i].n : '';
  bool free(int i) => i >= 0 && i < toks.length && !toks[i].used;

  /// [word] itself or with one or two attached letters (و ب ل ف ك).
  static String? stripPrefix(String w, Set<String> set) {
    if (set.contains(w)) return w;
    var s = w;
    for (var k = 0; k < 2 && s.length > 2; k++) {
      if (!'وبلفك'.contains(s[0])) break;
      s = s.substring(1);
      if (set.contains(s)) return s;
    }
    return null;
  }

  static bool isIn(String w, Set<String> set) => stripPrefix(w, set) != null;

  static bool verb(String w, Set<String> stems) {
    for (final s in stems) {
      if (w == s) return true;
      if (w.length > s.length &&
          w.startsWith(s) &&
          _suffixes.contains(w.substring(s.length))) {
        return true;
      }
    }
    final bare = w.length > 3 && w.startsWith('و') ? w.substring(1) : null;
    return bare != null && verb(bare, stems);
  }

  void use(int from, int count) {
    for (var i = from; i < from + count && i < toks.length; i++) {
      toks[i].used = true;
    }
    var p = from - 1;
    for (var k = 0; k < 2 && free(p) && _preps.contains(n(p)); k++, p--) {
      toks[p].used = true;
    }
  }

  static int? plainNumber(String w) {
    if (RegExp(r'^\d{1,6}$').hasMatch(w)) return int.parse(w);
    final word = _numbers[w];
    if (word != null) return word;
    if (w.length > 1 && 'بلو'.contains(w[0])) {
      final rest = w.substring(1);
      if (RegExp(r'^\d{1,6}$').hasMatch(rest)) return int.parse(rest);
      if (rest.length > 1) return _numbers[rest];
    }
    return null;
  }

  static const _tens = {20, 30, 40, 50, 60, 70, 80, 90};

  (int, int)? numberAt(int i) {
    if (!free(i)) return null;
    final v = plainNumber(n(i));
    if (v == null) return null;
    if (v >= 1 && v <= 9 && free(i + 1)) {
      final m = n(i + 1);
      if (m == 'عشر' || m == 'عشره') return (10 + v, 2);
      if (m.length > 2 && m.startsWith('و')) {
        final t =
            _numbers[m.substring(1)] ?? int.tryParse(m.substring(1)) ?? -1;
        if (_tens.contains(t)) return (v + t, 2);
      }
      if (m == 'و' && free(i + 2)) {
        final t = plainNumber(n(i + 2)) ?? -1;
        if (_tens.contains(t)) return (v + t, 3);
      }
    }
    return (v, 1);
  }

  static const _unitMinutes = <String, int>{
    'دقيقه': 1, 'دقايق': 1, 'د': 1, 'min': 1, 'mins': 1, 'minutes': 1, //
    'دقيقتين': 2, 'ساعه': 60, 'ساعات': 60, 'hour': 60, 'hours': 60,
    'ساعتين': 120, 'يوم': 1440, 'ايام': 1440, 'يومين': 2880, 'اسبوع': 10080,
    'اسابيع': 10080, 'اسبوعين': 20160, 'شهر': 43200, 'اشهر': 43200,
    'شهور': 43200, 'شهرين': 86400
  };
  static const _duals = {'دقيقتين', 'ساعتين', 'يومين', 'اسبوعين', 'شهرين'};

  /// Duration starting at [i]: minutes and number of tokens. Days and longer
  /// only where [days] is allowed ("بعد يومين", "قبل يوم").
  (int, int)? durationAt(int i, {bool days = false}) {
    var j = i;
    if (n(j) == 'ب' && free(j)) j++;
    if (!free(j)) return null;
    final compact =
        RegExp(r'^(\d{1,4})(د|دقيقه|دقايق|س|ساعه)$').firstMatch(n(j));
    if (compact != null) {
      final v = int.parse(compact.group(1)!);
      final u = compact.group(2)!;
      return (u == 'س' || u == 'ساعه' ? v * 60 : v, j + 1 - i);
    }
    var minutes = 0;
    var end = j;
    final fraction = stripPrefix(n(j), {'نص', 'نصف', 'ربع', 'ثلث'});
    final number = fraction == null ? numberAt(j) : null;
    if (fraction != null) {
      if (stripPrefix(n(j + 1), {'ساعه'}) == null || !free(j + 1)) {
        return null;
      }
      minutes = fraction == 'ربع'
          ? 15
          : fraction == 'ثلث'
              ? 20
              : 30;
      end = j + 2;
      return (minutes, end - i);
    }
    String? unit;
    if (number != null) {
      if (!free(j + number.$2)) return null;
      unit = stripPrefix(n(j + number.$2), _unitMinutes.keys.toSet());
      if (unit == null || _duals.contains(unit)) return null;
      minutes = number.$1 * _unitMinutes[unit]!;
      end = j + number.$2 + 1;
    } else {
      unit = stripPrefix(n(j), _unitMinutes.keys.toSet());
      if (unit == null || unit == 'د' || unit == 'ايام' || unit == 'ساعات') {
        return null;
      }
      minutes = _unitMinutes[unit]!;
      end = j + 1;
    }
    if (!days && minutes >= 1440) return null;
    if (unit == 'ساعه' || unit == 'ساعات' || unit == 'ساعتين') {
      final after = n(end);
      if (free(end) && (after == 'ونص' || after == 'ونصف')) {
        minutes += 30;
        end++;
      } else if (free(end) && after == 'وربع') {
        minutes += 15;
        end++;
      } else if (free(end) && after == 'وثلث') {
        minutes += 20;
        end++;
      } else if (free(end) &&
          after == 'و' &&
          (n(end + 1) == 'نص' || n(end + 1) == 'نصف')) {
        minutes += 30;
        end += 2;
      }
    }
    return (minutes, end - i);
  }

  // ---- slots ----
  DateTime? date;
  int? minute;
  int? duration;
  String repeat = 'none';
  int? reminder;
  String? priority;
  bool thisWeek = false, thisMonth = false, tonight = false;

  static DateTime? validDay(int y, int m, int d) {
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    final v = DateTime(y, m, d);
    return v.month == m && v.day == d ? v : null;
  }

  DateTime nextWeekday(int weekday, {bool strictlyNext = false}) {
    var add = (weekday - today.weekday) % 7;
    if (add == 0 && strictlyNext) add = 7;
    return today.add(Duration(days: add));
  }

  void matchRepeat() {
    for (var i = 0; i < toks.length; i++) {
      if (!free(i)) continue;
      final w = n(i);
      if (isIn(w, {'يوميا', 'يوميه'})) {
        repeat = 'daily';
        use(i, 1);
      } else if (isIn(w, {'اسبوعيا', 'اسبوعي'})) {
        repeat = 'weekly';
        use(i, 1);
      } else if (isIn(w, {'شهريا'})) {
        repeat = 'monthly';
        use(i, 1);
      } else if (isIn(w, {'كل'}) && free(i + 1)) {
        final m = n(i + 1);
        final day = _weekdays[m] ??
            _bareWeekdays[m] ??
            (m == 'يوم'
                ? (_weekdays[n(i + 2)] ?? _bareWeekdays[n(i + 2)])
                : null);
        if (day != null) {
          repeat = 'weekly';
          date ??= nextWeekday(day);
          use(i, m == 'يوم' ? 3 : 2);
        } else if (m == 'يوم') {
          repeat = 'daily';
          use(i, 2);
        } else if (m == 'اسبوع') {
          repeat = 'weekly';
          use(i, 2);
        } else if (m == 'شهر') {
          repeat = 'monthly';
          use(i, 2);
        }
      }
    }
  }

  void matchReminder() {
    for (var i = 0; i < toks.length; i++) {
      if (!free(i) || !isIn(n(i), {'قبل', 'قبلها', 'قبله', 'قبلهم'})) continue;
      final d = durationAt(i + 1, days: true);
      if (d == null) continue;
      reminder = ArabicCommandParser.snapReminder(d.$1);
      use(i, 1 + d.$2);
      if (free(i - 1) && verb(n(i - 1), {..._remindV, 'تذكير', 'بتذكير'})) {
        toks[i - 1].used = true;
      }
      return;
    }
  }

  void matchDates() {
    for (var i = 0; i < toks.length; i++) {
      if (!free(i)) continue;
      final w = n(i);
      final ymd =
          RegExp(r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})$').firstMatch(w);
      final dmy =
          RegExp(r'^(\d{1,2})[-/.](\d{1,2})(?:[-/.](\d{2,4}))?$').firstMatch(w);
      DateTime? found;
      var len = 1;
      if (ymd != null) {
        found = validDay(int.parse(ymd.group(1)!), int.parse(ymd.group(2)!),
            int.parse(ymd.group(3)!));
      } else if (dmy != null) {
        final y = dmy.group(3);
        final year = y == null
            ? today.year
            : (y.length == 2 ? 2000 + int.parse(y) : int.parse(y));
        found =
            validDay(year, int.parse(dmy.group(2)!), int.parse(dmy.group(1)!));
        if (found != null && y == null && found.isBefore(today)) {
          found = validDay(year + 1, found.month, found.day);
        }
      } else {
        final day = plainNumber(w);
        var k = i + 1;
        if (n(k) == 'من') k++;
        final month = _months[n(k)] ??
            (n(k).startsWith('ل') ? _months[n(k).substring(1)] : null);
        if (day != null && day >= 1 && day <= 31 && month != null) {
          final y = plainNumber(n(k + 1));
          final hasYear = y != null && y >= 2000 && y <= 2100;
          found = validDay(hasYear ? y : today.year, month, day);
          if (found != null && !hasYear && found.isBefore(today)) {
            found = validDay(today.year + 1, month, day);
          }
          len = k - i + 1 + (hasYear ? 1 : 0);
        }
      }
      if (found != null) {
        date = found;
        use(i, len);
        return;
      }
    }
  }

  void matchRelative() {
    for (var i = 0; i < toks.length; i++) {
      if (!free(i)) continue;
      final w = n(i);
      if (isIn(w, {'بعد', 'خلال'})) {
        if (free(i + 1) && isIn(n(i + 1), _tomorrow) && w.endsWith('بعد')) {
          date = today.add(const Duration(days: 2));
          use(i, 2);
          return;
        }
        final d = durationAt(i + 1, days: true);
        if (d != null) {
          if (d.$1 >= 1440) {
            date = today.add(Duration(days: d.$1 ~/ 1440));
          } else {
            final at = now.add(Duration(minutes: d.$1));
            date = DateTime(at.year, at.month, at.day);
            minute = at.hour * 60 + at.minute;
          }
          use(i, 1 + d.$2);
          return;
        }
      }
    }
    for (var i = 0; i < toks.length; i++) {
      if (!free(i)) continue;
      final w = n(i);
      if (isIn(w, {'اليوم', 'هاليوم'})) {
        date ??= today;
        use(i, 1);
      } else if (isIn(w, {'الليله', 'هالليله', 'الليلة'})) {
        date ??= today;
        tonight = true;
        use(i, 1);
      } else if (isIn(w, _tomorrow)) {
        date ??= today.add(const Duration(days: 1));
        use(i, 1);
      } else if ((w == 'الاسبوع' || w == 'الشهر') && _next.contains(n(i + 1))) {
        date ??= w == 'الاسبوع'
            ? today.add(const Duration(days: 7))
            : validDay(today.year, today.month + 1, today.day) ??
                DateTime(today.year, today.month + 2, 0);
        use(i, 2);
      } else if ((w == 'نهايه' || w == 'اخر' || w == 'بنهايه') &&
          (n(i + 1) == 'الشهر' || n(i + 1) == 'الاسبوع')) {
        date ??= n(i + 1) == 'الشهر'
            ? DateTime(today.year, today.month + 1, 0)
            : nextWeekday(DateTime.thursday);
        use(i, 2);
      } else if ((w == 'هذا' || w == 'هذه') &&
          (n(i + 1) == 'الاسبوع' || n(i + 1) == 'الشهر')) {
        if (n(i + 1) == 'الاسبوع') {
          thisWeek = true;
        } else {
          thisMonth = true;
        }
        use(i, 2);
      } else if (w == 'هالاسبوع' || w == 'الاسبوع') {
        thisWeek = true;
        use(i, 1);
      } else if (w == 'هالشهر') {
        thisMonth = true;
        use(i, 1);
      }
    }
  }

  void matchWeekday() {
    for (var i = 0; i < toks.length; i++) {
      if (!free(i)) continue;
      final w = n(i);
      final named = stripPrefix(w, _weekdays.keys.toSet());
      final day = named != null
          ? _weekdays[named]
          : (n(i - 1) == 'يوم' ? _bareWeekdays[w] : null);
      if (day == null) continue;
      final strict = _next.contains(n(i + 1));
      date ??= nextWeekday(day, strictlyNext: strict);
      use(i, strict ? 2 : 1);
      return;
    }
  }

  int applyMark(int hour, String? mark) {
    if (mark == null) return hour >= 1 && hour <= 7 ? hour + 12 : hour;
    if (_amMarks.contains(mark)) return hour == 12 ? 0 : hour;
    if (_noonMarks.contains(mark)) {
      return hour >= 1 && hour <= 6 ? hour + 12 : hour;
    }
    if (_nightMarks.contains(mark)) {
      if (hour == 12) return 0;
      if (hour >= 1 && hour <= 4) return hour;
    }
    return hour < 12 ? hour + 12 : hour;
  }

  String? markAt(int i) {
    if (!free(i)) return null;
    final all = {..._amMarks, ..._noonMarks, ..._pmMarks};
    return stripPrefix(n(i), all);
  }

  /// Parses an hour at [i] with its minute words and day-part mark.
  bool timeAt(int i, {required int consumedBefore, bool needMark = false}) {
    int? hour;
    int? mins;
    var j = i;
    final colon = RegExp(r'^[بع]?(\d{1,2}):(\d{2})$').firstMatch(n(j));
    final short = RegExp(r'^(\d{1,2})(ص|م|am|pm)$').firstMatch(n(j));
    String? mark;
    if (colon != null) {
      hour = int.parse(colon.group(1)!);
      mins = int.parse(colon.group(2)!);
      j++;
    } else if (short != null) {
      hour = int.parse(short.group(1)!);
      mark = short.group(2);
      mins = 0;
      j++;
    } else {
      final v = numberAt(j);
      if (v == null) return false;
      hour = v.$1;
      mins = 0;
      j += v.$2;
    }
    if (hour > 24 || mins > 59) return false;
    // Minute words: ونص، وربع، الا ربع، و 10 دقائق
    final a = n(j);
    if (free(j)) {
      if (a == 'ونص' || a == 'ونصف') {
        mins = 30;
        j++;
      } else if (a == 'وربع') {
        mins = 15;
        j++;
      } else if (a == 'وثلث') {
        mins = 20;
        j++;
      } else if (a == 'الا' && (n(j + 1) == 'ربع' || n(j + 1) == 'ثلث')) {
        mins = n(j + 1) == 'ربع' ? 45 : 40;
        hour = hour == 1 ? 12 : hour - 1;
        j += 2;
      } else if (a == 'و' && (n(j + 1) == 'نص' || n(j + 1) == 'نصف')) {
        mins = 30;
        j += 2;
      } else if (a.startsWith('و') &&
          plainNumber(a.substring(1)) != null &&
          isIn(n(j + 1), {'دقيقه', 'دقايق'})) {
        mins = plainNumber(a.substring(1))!.clamp(0, 59);
        j += 2;
      }
    }
    if (mark == null) {
      var k = j;
      if (n(k) == 'في' || n(k) == 'من') k++;
      final m = markAt(k);
      if (m != null) {
        mark = m;
        j = k + 1;
      }
    }
    if (needMark && mark == null) return false;
    if (mark == 'م' || mark == 'pm') mark = 'مساء';
    if (mark == 'ص' || mark == 'am') mark = 'صباحا';
    var h = hour == 24 ? 0 : applyMark(hour, mark);
    if (mark == null && tonight && h < 12 && h >= 5) h += 12;
    // "الساعة 8" said at 3 pm today means 8 pm, not a time already gone.
    if (mark == null && h < 12 && (date == null || date == today)) {
      final asSaid = DateTime(today.year, today.month, today.day, h, mins);
      if (asSaid.isBefore(now)) h += 12;
    }
    minute = (h % 24) * 60 + mins;
    use(i - consumedBefore, j - i + consumedBefore);
    return true;
  }

  void matchTime() {
    if (minute != null) return;
    for (var i = 0; i < toks.length; i++) {
      if (!free(i)) continue;
      if (isIn(n(i), {'الساعه'}) && timeAt(i + 1, consumedBefore: 1)) return;
    }
    for (var i = 0; i < toks.length; i++) {
      if (!free(i)) continue;
      final w = n(i);
      if (RegExp(r'^[بع]?\d{1,2}:\d{2}$').hasMatch(w) ||
          RegExp(r'^\d{1,2}(ص|م|am|pm)$').hasMatch(w)) {
        if (timeAt(i, consumedBefore: 0)) return;
      }
    }
    for (var i = 0; i < toks.length; i++) {
      if (free(i) && plainNumber(n(i)) != null) {
        if (timeAt(i, consumedBefore: 0, needMark: true)) return;
      }
    }
    for (var i = 0; i < toks.length; i++) {
      if (!free(i)) continue;
      final w = stripPrefix(n(i), _alone.keys.toSet());
      if (w == null) continue;
      var at = _alone[w]!;
      var from = i;
      if (n(i - 1) == 'بعد' && free(i - 1)) {
        at += 30;
        from--;
      } else if (n(i - 1) == 'قبل' && free(i - 1)) {
        at -= 30;
        from--;
      }
      minute = at;
      use(from, i - from + 1);
      return;
    }
  }

  void matchDuration() {
    for (var i = 0; i < toks.length; i++) {
      if (!free(i)) continue;
      var j = i;
      if (isIn(n(i), {'لمده', 'مده', 'مدتها', 'بمده', 'طولها', 'مدته'})) j++;
      final d = durationAt(j);
      if (d != null && d.$1 >= 1) {
        duration = d.$1;
        use(i, j - i + d.$2);
        return;
      }
    }
  }

  void matchPriority() {
    for (var i = 0; i < toks.length; i++) {
      if (!free(i)) continue;
      if (isIn(n(i), _urgent)) {
        priority = 'urgent';
        use(i, 1);
      } else if ((n(i) == 'اولويه' || n(i) == 'باولويه') &&
          (n(i + 1) == 'عاليه' || n(i + 1) == 'قصوى' || n(i + 1) == 'قصوي')) {
        priority = 'high';
        use(i, 2);
      } else if (n(i) == 'مهم') {
        priority ??= 'high';
        use(i, n(i + 1) == 'جدا' ? 2 : 1);
      }
    }
  }

  void slots() {
    matchRepeat();
    matchReminder();
    matchDates();
    matchRelative();
    matchWeekday();
    matchTime();
    matchDuration();
    matchPriority();
  }

  String reason = '';
  void matchReason() {
    for (var i = 0; i < toks.length; i++) {
      if (free(i) && _reasonWords.contains(n(i))) {
        reason = text.substring(toks[i].start).trim();
        for (var k = i; k < toks.length; k++) {
          toks[k].used = true;
        }
        return;
      }
    }
  }

  // ---- title ----
  static const _leadDrop = {
    'مهمه', 'المهمه', 'مهام', 'لي', 'لنا', 'ان', 'بان', 'اني', 'انني', 'عن', //
    'موعد', 'الموعد', 'جديده', 'جديد', 'باسم', 'اسمها', 'بعنوان', 'عنوانها',
    'عنوان', 'ب', 'هي', 'ما', 'شي', 'شيء', 'تذكير', 'بتذكير', 'اسمه',
    'يكون', 'تكون', 'على', 'علي', 'من', 'كمنجزه', 'كمنتهيه', 'منجزه', 'منجز',
    'مكتمله', 'منتهيه', 'كمكتمله', 'الى', 'الي', 'في', 'و', 'اللي', 'التي',
    'الذي', 'عنده', 'عندها', 'نفسي', 'لنفسي', 'اسمي', 'كلمه'
  };
  static const _tailDrop = {
    'في', 'على', 'علي', 'الى', 'الي', 'من', 'و', 'يوم', 'الساعه', 'لمده', //
    'ب', 'عند', 'تكون', 'اليوم', 'كمنجزه', 'منجزه', 'منجز', 'مكتمله',
    'كمكتمله', 'منتهيه', 'كمنتهيه', 'خلصت', 'تمت', 'انتهت', 'لي', 'بعد',
    'قبل', 'مع', 'الموعد', 'موعد', 'يا', 'لو', 'سمحت'
  };

  String title({Set<String> extraDrop = const {}}) {
    final rest = [
      for (final t in toks)
        if (!t.used && !extraDrop.contains(t.n)) t
    ];
    while (rest.isNotEmpty && _leadDrop.contains(rest.first.n)) {
      rest.removeAt(0);
    }
    while (rest.isNotEmpty && _tailDrop.contains(rest.last.n)) {
      rest.removeLast();
    }
    final words = [for (final t in rest) t.raw];
    if (words.isNotEmpty) {
      // "بالاختبار" → "الاختبار" when it opens the title.
      final first = ArabicCommandParser.normalize(words.first);
      if (first.startsWith('بال') && first.length > 4) {
        words[0] = words.first.substring(1);
      }
    }
    return words
        .join(' ')
        .replaceAll(RegExp(r'^[\s:،,.«»"]+|[\s:،,.«»"؟?!]+$'), '')
        .trim();
  }

  // ---- intent ----
  int verbIndex = -1;

  String get lead {
    var i = 0;
    while (i < toks.length - 1 && _fillers.contains(n(i))) {
      i++;
    }
    verbIndex = i;
    return n(i);
  }

  bool hasAny(Set<String> words) => toks.any((t) => isIn(t.n, words));
  bool phrase(List<String> list) {
    final joined = ' ${toks.map((t) => t.n).join(' ')} ';
    return list.any((p) => joined.contains(' $p '));
  }

  String? eventType() {
    for (final t in toks) {
      final k = stripPrefix(t.n, _eventTypes.keys.toSet());
      if (k != null) return _eventTypes[k];
    }
    return null;
  }

  void useLead() {
    for (var i = 0; i <= verbIndex && i < toks.length; i++) {
      toks[i].used = true;
    }
  }

  AssistantCommand cmd(AssistantIntent intent,
          {String title = '',
          String body = '',
          String eventType = 'other',
          String? goalMetric,
          int? goalTarget,
          DateTime? dueDate,
          String? themeMode,
          int textStep = 0,
          BriefingPeriod period = BriefingPeriod.today}) =>
      AssistantCommand(
        intent: intent,
        text: text,
        title: title,
        body: body,
        date: dueDate ?? date,
        minuteOfDay: minute,
        durationMinutes: duration,
        repeat: repeat,
        reminderMinutes: reminder,
        eventType: eventType,
        priority: priority,
        goalMetric: goalMetric,
        goalTarget: goalTarget,
        themeMode: themeMode,
        textStep: textStep,
        period: period,
        reason: reason,
      );

  AssistantCommand run() {
    if (toks.isEmpty) {
      return AssistantCommand(intent: AssistantIntent.unknown, text: text);
    }
    final v = lead;
    final all = toks.map((t) => t.n).toSet();
    final count = toks.length;

    if (all.any((w) => w.startsWith('تراجع')) ||
        (count <= 2 && verb(v, {'ارجع', 'رجع', 'استرجع'}))) {
      return cmd(AssistantIntent.undo);
    }
    if (phrase(_help) ||
        (count <= 2 &&
            verb(v, {'ساعدني', 'مساعده', 'مرحبا', 'هلا', 'اهلا', 'السلام'}))) {
      return cmd(AssistantIntent.help);
    }
    final event = eventType();
    final task = hasAny(_taskNouns);
    if (hasAny(_sensitive) && verb(v, _changeV) && event == null && !task) {
      return cmd(AssistantIntent.restricted);
    }
    final darkWord = hasAny(_themeDark);
    final lightWord = hasAny(_themeLight);
    final systemWord = hasAny(_themeSystem) &&
        hasAny({'الوضع', 'وضع', 'المظهر', 'الثيم', 'ثيم'});
    if ((darkWord || lightWord || systemWord) &&
        (verb(v, _themeV) || hasAny({'الوضع', 'المظهر', 'الثيم', 'ثيم'})) &&
        event == null &&
        !task) {
      final off = toks.any((t) => verb(t.n, _themeOff));
      final mode = systemWord
          ? 'system'
          : darkWord
              ? (off ? 'light' : 'dark')
              : (off ? 'dark' : 'light');
      return cmd(AssistantIntent.setTheme, themeMode: mode);
    }
    if (hasAny(_textNouns) && (verb(v, _bigger) || verb(v, _smaller))) {
      return cmd(AssistantIntent.textSize, textStep: verb(v, _bigger) ? 1 : -1);
    }

    // Notes keep their text exactly; dates inside a note belong to the note.
    if (_noteNouns.contains(v) ||
        (verb(v, {
              'اكتب',
              'دون',
              'قيد',
              'احفظ',
              'خزن',
              'سجل',
              'اضف',
              'ضيف',
              'ضف',
              'حط'
            }) &&
            hasAny(_noteNouns)) ||
        verb(v, {'دون', 'قيد'})) {
      return note();
    }
    if (hasAny(_focusNouns) &&
        (verb(v, _startV) || _focusNouns.contains(v) || v == 'جلسه')) {
      useLead();
      slots();
      return cmd(AssistantIntent.startFocus, title: focusTitle());
    }
    if (hasAny(_goalNouns) && !verb(v, _deleteV)) {
      return goal();
    }
    if (verb(v, _completeV) &&
        (v != 'تم' || hasAny({'انجاز', 'اكمال', 'الانتهاء', 'انهاء'})) &&
        (!{'علم', 'اعتبر', 'اشر', 'سجلت'}.contains(v) ||
            hasAny({
              'منجزه',
              'منجز',
              'كمنجزه',
              'مكتمله',
              'كمكتمله',
              'منتهيه',
              'كمنتهيه',
              'انجاز',
              'مكتمل'
            }))) {
      useLead();
      for (final t in toks) {
        if ({'انجاز', 'اكمال', 'الانتهاء', 'انهاء'}.contains(t.n)) {
          t.used = true;
        }
      }
      slots();
      return cmd(AssistantIntent.completeTask, title: title());
    }
    if (verb(v, _deleteV)) {
      useLead();
      slots();
      final isEvent = event != null && !hasAny({'مهمه', 'المهمه'});
      return cmd(
          isEvent ? AssistantIntent.cancelEvent : AssistantIntent.deleteTask,
          title: title(),
          eventType: event ?? 'other');
    }
    if (verb(v, _moveV)) {
      useLead();
      matchReason();
      slots();
      final isEvent = event != null && !hasAny({'مهمه', 'المهمه'});
      return cmd(
          isEvent ? AssistantIntent.moveEvent : AssistantIntent.postponeTask,
          title: title(),
          eventType: event ?? 'other');
    }
    final adding = verb(v, _addV);
    final reminding = verb(v, _remindV);
    final having = verb(v, _haveV);
    if (!adding && !reminding && phrase(_briefing)) {
      return cmd(AssistantIntent.briefing, period: periodOf(all));
    }
    if (adding ||
        reminding ||
        having ||
        _eventTypes.containsKey(v) ||
        task && _taskNouns.contains(v)) {
      // A sentence that opens with its subject ("مذاكرة الشبكات ...") keeps it.
      if (adding || reminding || having) useLead();
      slots();
      final explicitTask = hasAny({'مهمه', 'المهمه', 'مهام', 'واجب', 'الواجب'});
      final studyOnly = event == 'study' && hasAny(_studyWords);
      final asEvent = !explicitTask &&
          ((event != null && !studyOnly) ||
              repeat != 'none' ||
              ((reminding || having) && minute != null) ||
              (!task && minute != null && adding));
      if (having && !asEvent && event == null && !task) {
        return cmd(AssistantIntent.briefing, period: periodOf(all));
      }
      if (reminding) reminder ??= 0;
      return cmd(asEvent ? AssistantIntent.addEvent : AssistantIntent.addTask,
          title: title(),
          eventType: !asEvent
              ? 'other'
              : event ?? (hasAny(_studyWords) ? 'study' : 'other'));
    }
    if (verb(v, _searchV)) {
      useLead();
      return cmd(AssistantIntent.search, title: title(extraDrop: {'عن'}));
    }
    if (verb(v, _navV)) {
      useLead();
      return cmd(AssistantIntent.navigate,
          title:
              title(extraDrop: {'شاشه', 'صفحه', 'قسم', 'نظام', 'واجهه', 'لي'}));
    }
    if (phrase(_briefing)) {
      return cmd(AssistantIntent.briefing, period: periodOf(all));
    }
    return cmd(AssistantIntent.unknown, title: text.trim());
  }

  BriefingPeriod periodOf(Set<String> all) {
    if (all.any((w) => w.contains('متاخر') || w == 'فاتني')) {
      return BriefingPeriod.overdue;
    }
    if (all.any((w) => isIn(w, _tomorrow))) return BriefingPeriod.tomorrow;
    if (all.any((w) => w.contains('الاسبوع') || w == 'اسبوعي')) {
      return BriefingPeriod.week;
    }
    return BriefingPeriod.today;
  }

  String focusTitle() {
    for (var i = 0; i < toks.length; i++) {
      if (free(i) &&
          {'على', 'علي', 'عن', 'في', 'لماده', 'لمادة', 'لـ'}.contains(n(i))) {
        final t = title(extraDrop: {..._focusNouns, 'جلسه', 'لمده'});
        if (t.isNotEmpty) return t;
      }
    }
    return title(
        extraDrop: {..._focusNouns, 'جلسه', 'لمده', 'دراسه', 'مذاكره'});
  }

  AssistantCommand note() {
    // Content after a colon wins; otherwise everything after the trigger.
    final colon = text.indexOf(':');
    var body = '';
    if (colon >= 0) {
      body = text.substring(colon + 1).trim();
    } else {
      var i = verbIndex + 1;
      while (i < toks.length &&
          ({
            'ملاحظه',
            'ملاحظات',
            'فكره',
            'ملخص',
            'مذكره',
            'خاطره',
            'نوت',
            'ان',
            'بان',
            'عن',
            'لي',
            'جديده',
            'فيها',
            'تقول',
            'هي'
          }.contains(n(i)))) {
        i++;
      }
      body = i < toks.length ? text.substring(toks[i].start).trim() : '';
    }
    final firstLine = body.split('\n').first.trim();
    final words = firstLine.split(RegExp(r'\s+'));
    var heading = words.take(8).join(' ');
    if (heading.length > 60) heading = '${heading.substring(0, 57)}…';
    return AssistantCommand(
        intent: AssistantIntent.addNote,
        text: text,
        title: heading.replaceAll(RegExp(r'[\s:،,.]+$'), ''),
        body: body);
  }

  static const _metricWords = <String, String>{
    'مهمه': 'tasks', 'مهام': 'tasks', 'مهمات': 'tasks', 'المهام': 'tasks', //
    'درس': 'lessons', 'دروس': 'lessons', 'الدروس': 'lessons',
    'عناصر': 'lessons', 'عنصر': 'lessons', 'وحده': 'lessons',
    'وحدات': 'lessons',
    'تركيز': 'focus_minutes', 'التركيز': 'focus_minutes',
    'تقييم': 'assessments', 'تقييمات': 'assessments', 'اختبارات': 'assessments',
    'اختبار': 'assessments', 'خطوه': 'journey_steps', 'خطوات': 'journey_steps',
    'رحله': 'journey_steps', 'رحلات': 'journey_steps'
  };

  AssistantCommand goal() {
    useLead();
    for (final t in toks) {
      if (_goalNouns.contains(t.n)) t.used = true;
    }
    slots();
    String? metric;
    for (final t in toks) {
      final k = stripPrefix(t.n, _metricWords.keys.toSet());
      if (k != null) {
        metric = _metricWords[k];
        if (metric == 'focus_minutes') break;
      }
    }
    if (duration != null) metric = 'focus_minutes';
    int? target;
    if (metric == 'focus_minutes' && duration != null) {
      target = duration;
    } else {
      for (var i = 0; i < toks.length; i++) {
        final v = free(i) ? numberAt(i) : null;
        if (v != null && v.$1 >= 1) {
          target = v.$1;
          break;
        }
      }
    }
    DateTime? due = date;
    if (due == null && thisWeek) due = nextWeekday(DateTime.friday);
    if (due == null && thisMonth) {
      due = DateTime(today.year, today.month + 1, 0);
    }
    final heading = title(extraDrop: {'ان', 'اريد', 'هو', 'يكون'});
    return cmd(AssistantIntent.addGoal,
        title: heading, goalMetric: metric, goalTarget: target, dueDate: due);
  }
}
