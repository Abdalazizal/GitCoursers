import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/home/home_recommendation_controls.dart';
import 'package:smart_horizons_academy/core/home/recommendation_decision_log.dart';
import 'package:smart_horizons_academy/core/home/recommendation_outcomes.dart';
import 'package:smart_horizons_academy/core/home/recommendation_study_windows.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';

void main() {
  test('date exception stores three independent periods and preserves breaks',
      () {
    final exceptions = RecommendationStudyWindows.normalizeExceptions({
      '2026-11-20': {
        'periods': [
          {'start': 420, 'end': 540},
          {'start': 600, 'end': 720},
          {'start': 960, 'end': 1080},
        ]
      },
    });
    final slots = RecommendationStudyWindows.periods(
        DateTime(2026, 11, 20), null,
        exceptions: exceptions);
    expect(slots.length, 3);
    expect(slots[1]['start'], 600);
    expect(
        RecommendationStudyWindows.normalizeExceptions({
          '2026-11-20': {
            'periods': [
              {'start': 420, 'end': 610},
              {'start': 600, 'end': 720},
            ]
          },
        }),
        isEmpty);
  });

  test('postponement is a separate decision and does not change the lesson',
      () {
    final now = DateTime.utc(2026, 11, 19, 12);
    final suggestion = <String, dynamic>{'type': 'lesson', 'id': 'lesson-1'};
    final saved =
        HomeRecommendationControls.dismiss([], suggestion, now, days: 3);
    final decisions = RecommendationDecisionLog.append([],
        action: 'postponed',
        key: HomeRecommendationControls.key(suggestion),
        at: now,
        reason: 'postponed 3 days');
    expect(suggestion, {'type': 'lesson', 'id': 'lesson-1'});
    expect(
        HomeRecommendationControls.visible([suggestion], saved, now), isEmpty);
    expect(
        HomeRecommendationControls.visible(
                [suggestion], saved, now.add(const Duration(days: 4)))
            .length,
        1);
    expect(
        RecommendationOutcomes.summary(decisions, [], DateTime(2026, 11, 19),
            DateTime(2026, 11, 20))['postponed'],
        1);
  });

  test('Hive roundtrip restores date exceptions and decision history',
      () async {
    final dir = await Directory.systemTemp.createTemp('v541_recommendations_');
    Hive.init(dir.path);
    final box = await Hive.openBox<String>('recommendations_v541');
    try {
      final store = LocalStore.fromBox(box);
      final settings = HomeHub.normalizeSettings({
        'recommendationDateExceptions': {
          '2026-11-20': {
            'periods': [
              {'start': 420, 'end': 540},
              {'start': 600, 'end': 720},
            ]
          }
        },
        'recommendationDecisionLog': [
          {
            'action': 'postponed',
            'key': 'lesson:lesson-1',
            'at': '2026-11-19T12:00:00Z',
            'reason': '3 days'
          },
        ],
      });
      await store.write(HomeHub.settingsKey, _json(settings));
      await box.flush();
      await box.close();
      final reopened = await Hive.openBox<String>('recommendations_v541');
      final raw = reopened.get(HomeHub.settingsKey);
      expect(raw, isNotNull);
      final decoded = _decode(raw!);
      final restored = HomeHub.normalizeSettings(decoded);
      expect((restored['recommendationDecisionLog'] as List).single['action'],
          'postponed');
      expect(
          RecommendationStudyWindows.periods(DateTime(2026, 11, 20), null,
                  exceptions: restored['recommendationDateExceptions'])
              .length,
          2);
      await reopened.close();
    } finally {
      await Hive.close();
      await dir.delete(recursive: true);
    }
  });
}

String _json(Object value) => jsonEncode(value);
Map<String, dynamic> _decode(String raw) =>
    Map<String, dynamic>.from(jsonDecode(raw) as Map);
