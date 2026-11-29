/// Arabic shaping for PDF text. Letters are joined through their presentation forms, lam-alef
/// pairs become ligatures, and each Arabic run is reversed so it can be drawn left to right.
/// This is not the full Unicode bidi algorithm: Latin and digit runs keep their order, and the
/// line order is reversed as runs. Harakat are kept as they are.
class ArabicShaper {
  const ArabicShaper._();

  /// Forms per letter: [isolated, final, initial, medial]. Zero means the font has no such form.
  static const _forms = <int, List<int>>{
    0x0621: [0xFE80, 0x0000, 0x0000, 0x0000],
    0x0622: [0xFE81, 0xFE82, 0x0000, 0x0000],
    0x0623: [0xFE83, 0xFE84, 0x0000, 0x0000],
    0x0624: [0xFE85, 0xFE86, 0x0000, 0x0000],
    0x0625: [0xFE87, 0xFE88, 0x0000, 0x0000],
    0x0626: [0xFE89, 0xFE8A, 0xFE8B, 0xFE8C],
    0x0627: [0xFE8D, 0xFE8E, 0x0000, 0x0000],
    0x0628: [0xFE8F, 0xFE90, 0xFE91, 0xFE92],
    0x0629: [0xFE93, 0xFE94, 0x0000, 0x0000],
    0x062A: [0xFE95, 0xFE96, 0xFE97, 0xFE98],
    0x062B: [0xFE99, 0xFE9A, 0xFE9B, 0xFE9C],
    0x062C: [0xFE9D, 0xFE9E, 0xFE9F, 0xFEA0],
    0x062D: [0xFEA1, 0xFEA2, 0xFEA3, 0xFEA4],
    0x062E: [0xFEA5, 0xFEA6, 0xFEA7, 0xFEA8],
    0x062F: [0xFEA9, 0xFEAA, 0x0000, 0x0000],
    0x0630: [0xFEAB, 0xFEAC, 0x0000, 0x0000],
    0x0631: [0xFEAD, 0xFEAE, 0x0000, 0x0000],
    0x0632: [0xFEAF, 0xFEB0, 0x0000, 0x0000],
    0x0633: [0xFEB1, 0xFEB2, 0xFEB3, 0xFEB4],
    0x0634: [0xFEB5, 0xFEB6, 0xFEB7, 0xFEB8],
    0x0635: [0xFEB9, 0xFEBA, 0xFEBB, 0xFEBC],
    0x0636: [0xFEBD, 0xFEBE, 0xFEBF, 0xFEC0],
    0x0637: [0xFEC1, 0xFEC2, 0xFEC3, 0xFEC4],
    0x0638: [0xFEC5, 0xFEC6, 0xFEC7, 0xFEC8],
    0x0639: [0xFEC9, 0xFECA, 0xFECB, 0xFECC],
    0x063A: [0xFECD, 0xFECE, 0xFECF, 0xFED0],
    0x0641: [0xFED1, 0xFED2, 0xFED3, 0xFED4],
    0x0642: [0xFED5, 0xFED6, 0xFED7, 0xFED8],
    0x0643: [0xFED9, 0xFEDA, 0xFEDB, 0xFEDC],
    0x0644: [0xFEDD, 0xFEDE, 0xFEDF, 0xFEE0],
    0x0645: [0xFEE1, 0xFEE2, 0xFEE3, 0xFEE4],
    0x0646: [0xFEE5, 0xFEE6, 0xFEE7, 0xFEE8],
    0x0647: [0xFEE9, 0xFEEA, 0xFEEB, 0xFEEC],
    0x0648: [0xFEED, 0xFEEE, 0x0000, 0x0000],
    0x0649: [0xFEEF, 0xFEF0, 0x0000, 0x0000],
    0x064A: [0xFEF1, 0xFEF2, 0xFEF3, 0xFEF4],
  };

  /// Lam with alef: [isolated, final] ligature for each alef variant.
  static const _lam = <int, List<int>>{
    0x0622: [0xFEF5, 0xFEF6],
    0x0623: [0xFEF7, 0xFEF8],
    0x0625: [0xFEF9, 0xFEFA],
    0x0627: [0xFEFB, 0xFEFC],
  };

  static const _dual = <int>{
    0x0626,
    0x0628,
    0x062A,
    0x062B,
    0x062C,
    0x062D,
    0x062E,
    0x0633,
    0x0634,
    0x0635,
    0x0636,
    0x0637,
    0x0638,
    0x0639,
    0x063A,
    0x0641,
    0x0642,
    0x0643,
    0x0644,
    0x0645,
    0x0646,
    0x0647,
    0x064A
  };
  static const _right = <int>{
    0x0622,
    0x0623,
    0x0624,
    0x0625,
    0x0627,
    0x0629,
    0x062F,
    0x0630,
    0x0631,
    0x0632,
    0x0648,
    0x0649
  };

  static bool isMark(int c) => (c >= 0x064B && c <= 0x065F) || c == 0x0670;

  static bool isArabicBlock(int c) =>
      (c >= 0x0600 && c <= 0x06FF) || (c >= 0xFE70 && c <= 0xFEFF);

  static bool canJoinLeft(int c) => _dual.contains(c);

  static bool canJoinRight(int c) => _dual.contains(c) || _right.contains(c);

  static int? _prevBase(List<int> cps, int i) {
    var j = i - 1;
    while (j >= 0 && isMark(cps[j])) {
      j--;
    }
    return j >= 0 ? cps[j] : null;
  }

  static int? _nextBase(List<int> cps, int i) {
    var j = i + 1;
    while (j < cps.length && isMark(cps[j])) {
      j++;
    }
    return j < cps.length ? cps[j] : null;
  }

  /// Presentation-form code points for [text] in logical order.
  static List<int> shape(String text) {
    final cps = text.runes.toList();
    final out = <int>[];
    var i = 0;
    while (i < cps.length) {
      final c = cps[i];
      if (isMark(c) || !_forms.containsKey(c)) {
        out.add(c);
        i++;
        continue;
      }
      final p = _prevBase(cps, i);
      final n = _nextBase(cps, i);
      final joinsPrev = p != null && canJoinLeft(p) && canJoinRight(c);
      final joinsNext = n != null && canJoinLeft(c) && canJoinRight(n);
      if (c == 0x0644 && i + 1 < cps.length && _lam.containsKey(cps[i + 1])) {
        out.add(_lam[cps[i + 1]]![joinsPrev ? 1 : 0]);
        i += 2;
        continue;
      }
      final form =
          joinsPrev && joinsNext ? 3 : (joinsPrev ? 1 : (joinsNext ? 2 : 0));
      final forms = _forms[c]!;
      out.add(forms[form] != 0 ? forms[form] : forms[0]);
      i++;
    }
    return out;
  }

  /// Tokens of one logical line in visual (left-to-right) order. Arabic-block runs come out
  /// shaped and reversed; other runs keep their order. [arabic] tells which font draws the token.
  static List<({String text, bool arabic})> visualTokens(String line) {
    final runs = <({bool arabic, List<int> cps})>[];
    for (final c in line.runes) {
      final ar = isArabicBlock(c);
      if (runs.isNotEmpty && runs.last.arabic == ar) {
        runs.last.cps.add(c);
      } else {
        runs.add((arabic: ar, cps: [c]));
      }
    }
    final out = <({String text, bool arabic})>[];
    for (final r in runs.reversed) {
      if (r.arabic) {
        out.add((
          text:
              String.fromCharCodes(shape(String.fromCharCodes(r.cps)).reversed),
          arabic: true
        ));
      } else {
        out.add((text: String.fromCharCodes(r.cps), arabic: false));
      }
    }
    return out;
  }
}
