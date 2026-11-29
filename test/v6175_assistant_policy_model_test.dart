import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/academy/assistant/assistant_policy_model.dart';
import 'package:smart_horizons_academy/features/academy/assistant/assistant_result_model.dart';

void main() {
  final policy = <String, dynamic>{
    'revision': 1,
    'externalEnabled': false,
    'localEnabled': true,
    'dailyLimit': 8,
    'institutionDailyLimit': 1000,
    'localDailyLimit': 30
  };
  test('policy roundtrip and rejects out-of-range quota', () {
    expect(AssistantPolicyModel.fromMap(policy).toMap(), policy);
    expect(() => AssistantPolicyModel.fromMap({...policy, 'dailyLimit': 31}),
        throwsFormatException);
  });
  test('local result never interpreted as external answer', () {
    final result = {
      'scope': 'published_lesson_source_search',
      'sources': [
        {'id': 'B1P1', 'title': 'مصدر', 'excerpt': 'نص', 'paragraph': 1}
      ],
      'quota': {'used': 1, 'limit': 30, 'dayUtc': '2026-11-26'}
    };
    expect(AssistantResultModel.fromMap(result, local: true).answer, isNull);
    expect(() => AssistantResultModel.fromMap(result, local: false),
        throwsFormatException);
  });
}
