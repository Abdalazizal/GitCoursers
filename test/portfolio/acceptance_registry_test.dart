// Guards assets/data/portfolio_acceptance_first50.json: every one of the first
// 50 portfolio systems carries its own acceptance line, files that exist, and
// tests that are declared, word for word, in the files it names.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/enterprise/portfolio_acceptance.dart';

String acceptanceLine(String description) =>
    RegExp(r'\*\*القبول القابل لإعادة الاختبار:\*\*\s*\*\*(.+?)\*\*')
        .firstMatch(description)!
        .group(1)!
        .trim();

/// True when [name] is the title of a test declared in [source].
bool declares(String source, String name) {
  for (final quote in const ["'", '"']) {
    final pattern = RegExp(
        r'\b(test|testWidgets)\(\s*' + RegExp.escape('$quote$name$quote'));
    if (pattern.hasMatch(source)) return true;
  }
  return false;
}

void main() {
  final raw = File(PortfolioAcceptance.asset).readAsStringSync();
  final registry = PortfolioAcceptance.parse(raw);
  final requirements = (jsonDecode(
          File('assets/data/enterprise_requirements.json').readAsStringSync())
      as List)
    ..cast<Map>();
  final first50 = requirements.take(50).cast<Map>().toList();

  test('the registry holds exactly the first 50 systems, in portfolio order',
      () {
    expect(registry.systems.keys.toList(), [for (final r in first50) r['id']]);
    expect(first50.last['id'], 'section_06_item_05');
  });

  test('each system repeats its own title and acceptance line unchanged', () {
    for (final r in first50) {
      final e = registry[r['id'] as String]!;
      expect(e.title, r['title'], reason: e.id);
      expect(e.acceptance, acceptanceLine(r['description'] as String),
          reason: e.id);
    }
  });

  test('every implementation file exists', () {
    for (final e in registry.systems.values) {
      for (final f in e.implementation) {
        expect(File(f).existsSync(), isTrue, reason: '${e.id}: $f');
      }
    }
  });

  test('every test is declared word for word in the file it names', () {
    final sources = <String, String>{};
    for (final e in registry.systems.values) {
      expect(e.tests, isNotEmpty, reason: e.id);
      for (final t in e.tests) {
        if (t.runner == 'flutter') {
          expect(t.file, matches(RegExp(r'^test/.+_test\.dart$')),
              reason: '${e.id}: ${t.file}');
        } else {
          expect(t.file, matches(RegExp(r'^backend/test/.+\.test\.cjs$')),
              reason: '${e.id}: ${t.file}');
        }
        final file = File(t.file);
        expect(file.existsSync(), isTrue, reason: '${e.id}: ${t.file}');
        final source =
            sources.putIfAbsent(t.file, () => file.readAsStringSync());
        expect(declares(source, t.name), isTrue,
            reason: '${e.id}: "${t.name}" is not a test in ${t.file}');
      }
    }
  });

  test('the registry ships with the app', () {
    expect(File('pubspec.yaml').readAsStringSync(),
        contains('- ${PortfolioAcceptance.asset}'));
  });

  test('the registry states its limits instead of claiming certification', () {
    expect(registry.limits, contains('لا تغني عن قبول بشري'));
    expect(
        registry.coveredIn([for (final r in first50) r['id'] as String]), 50);
    expect(registry.coveredIn(['section_06_item_06', 'section_15_item_10']), 0);
  });

  group('a malformed registry is refused as a whole', () {
    Map<String, dynamic> copy() => jsonDecode(raw) as Map<String, dynamic>;

    test('a duplicate system', () {
      final doc = copy();
      (doc['systems'] as List).add((doc['systems'] as List).first);
      expect(() => PortfolioAcceptance.parse(jsonEncode(doc)),
          throwsFormatException);
    });

    test('a system without tests', () {
      final doc = copy();
      ((doc['systems'] as List).first as Map)['tests'] = [];
      expect(() => PortfolioAcceptance.parse(jsonEncode(doc)),
          throwsFormatException);
    });

    test('an unknown runner or a blank test name', () {
      for (final bad in [
        {'file': 'test/a_test.dart', 'name': 'x', 'runner': 'manual'},
        {'file': 'test/a_test.dart', 'name': ' ', 'runner': 'flutter'},
      ]) {
        final doc = copy();
        ((doc['systems'] as List).first as Map)['tests'] = [bad];
        expect(() => PortfolioAcceptance.parse(jsonEncode(doc)),
            throwsFormatException);
      }
    });

    test('an unknown schema', () {
      final doc = copy()..['schema'] = 2;
      expect(() => PortfolioAcceptance.parse(jsonEncode(doc)),
          throwsFormatException);
    });
  });
}
