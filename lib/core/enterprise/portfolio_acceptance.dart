import 'dart:convert';

import 'package:flutter/services.dart';

/// One automated test that proves part of a system's acceptance line.
class AcceptanceTestRef {
  const AcceptanceTestRef(
      {required this.file, required this.name, required this.runner});
  final String file;
  final String name;

  /// `flutter` (Unit/Widget test) or `node` (server test).
  final String runner;

  String get runnerLabel => runner == 'node' ? 'اختبار خادم' : 'اختبار Flutter';
}

/// The recorded automated acceptance evidence of one portfolio system.
class AcceptanceEvidence {
  const AcceptanceEvidence(
      {required this.id,
      required this.title,
      required this.acceptance,
      required this.implementation,
      required this.tests,
      required this.limits});
  final String id;
  final String title;

  /// The system's own «القبول القابل لإعادة الاختبار» line.
  final String acceptance;
  final List<String> implementation;
  final List<AcceptanceTestRef> tests;

  /// What the evidence does not prove; empty when nothing special applies.
  final String limits;

  int get serverTests => tests.where((t) => t.runner == 'node').length;
}

/// Automated acceptance evidence for portfolio systems, read from a bundled
/// registry. It lists tests in the repository; it is not a record of a run,
/// and it never stands in for the manual review kept by RequirementTracker.
class PortfolioAcceptance {
  const PortfolioAcceptance(
      {required this.systems, required this.scope, required this.limits});

  static const asset = 'assets/data/portfolio_acceptance_first50.json';
  static const runners = {'flutter', 'node'};

  final Map<String, AcceptanceEvidence> systems;
  final String scope;
  final String limits;

  static const empty = PortfolioAcceptance(systems: {}, scope: '', limits: '');

  AcceptanceEvidence? operator [](String id) => systems[id];

  int coveredIn(Iterable<String> ids) => ids.where(systems.containsKey).length;

  /// Parses and checks the registry. Any malformed entry rejects the whole
  /// file, so a broken registry never shows partial evidence as complete.
  static PortfolioAcceptance parse(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map || decoded['schema'] != 1) {
      throw const FormatException('سجل أدلة القبول بصيغة غير معروفة');
    }
    final rows = decoded['systems'];
    if (rows is! List || rows.isEmpty) {
      throw const FormatException('سجل أدلة القبول فارغ');
    }
    final systems = <String, AcceptanceEvidence>{};
    for (final row in rows) {
      if (row is! Map) throw const FormatException('سطر نظام غير صالح');
      final id = _text(row['id'], 'id');
      if (systems.containsKey(id)) {
        throw FormatException('نظام مكرر في سجل القبول: $id');
      }
      final tests = row['tests'];
      if (tests is! List || tests.isEmpty) {
        throw FormatException('لا توجد اختبارات للنظام $id');
      }
      final implementation = row['implementation'];
      if (implementation is! List || implementation.isEmpty) {
        throw FormatException('لا توجد ملفات تنفيذ للنظام $id');
      }
      systems[id] = AcceptanceEvidence(
          id: id,
          title: _text(row['title'], 'title'),
          acceptance: _text(row['acceptance'], 'acceptance'),
          implementation: [
            for (final f in implementation) _text(f, 'implementation')
          ],
          tests: [
            for (final t in tests)
              if (t is Map && runners.contains(t['runner']))
                AcceptanceTestRef(
                    file: _text(t['file'], 'file'),
                    name: _text(t['name'], 'name'),
                    runner: t['runner'] as String)
              else
                throw FormatException('مرجع اختبار غير صالح في $id')
          ],
          limits: row['limits'] is String ? row['limits'] as String : '');
    }
    return PortfolioAcceptance(
        systems: systems,
        scope: decoded['scope'] is String ? decoded['scope'] as String : '',
        limits: decoded['limits'] is String ? decoded['limits'] as String : '');
  }

  static Future<PortfolioAcceptance> load([AssetBundle? bundle]) async =>
      parse(await (bundle ?? rootBundle).loadString(asset));

  static String _text(Object? value, String field) {
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('حقل فارغ في سجل القبول: $field');
    }
    return value;
  }
}
