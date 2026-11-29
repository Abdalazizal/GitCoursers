import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_indicators.dart';

void main() {
  final nodes = <Map<String, dynamic>>[
    {'id': 'm', 'title': 'الرياضيات', 'level': 1, 'parentId': ''},
    {'id': 'n1', 'title': 'درس 1', 'level': 5, 'parentId': 'm'},
    {'id': 'n2', 'title': 'درس 2', 'level': 5, 'parentId': 'm'},
    {'id': 'n3', 'title': 'درس 3', 'level': 5, 'parentId': 'm'},
    {'id': 'x', 'title': 'درس بلا مادة', 'level': 5, 'parentId': ''},
    {'id': 'u', 'title': 'وحدة', 'level': 4, 'parentId': 'm'},
  ];
  final progress = <Map<String, dynamic>>[
    {'id': 'n1', 'status': 2},
    {'id': 'n2', 'status': 1},
    {'id': 'x', 'status': 2},
  ];

  test(
      'subject completion counts only lessons under a subject, by current status',
      () {
    final rows = PerformanceIndicators.subjectCompletion(
        nodes: nodes, progress: progress);
    expect(rows.length, 1);
    expect(rows.single['subject'], 'الرياضيات');
    expect(rows.single['done'], 1);
    expect(rows.single['total'], 3);
    expect(rows.single['percent'], 33);
  });

  test(
      'report text lists the counts, average, subject completion and the self-reported note',
      () {
    final text = PerformanceIndicators.reportText(
      days: 7,
      subjectLabel: 'كل المواد',
      counts: const {
        'tasks': 2,
        'previousTasks': 1,
        'lessons': 1,
        'previousLessons': 0,
        'assessments': 1,
        'previousAssessments': 1,
      },
      average: 50,
      completion: const [
        {'subject': 'الرياضيات', 'done': 1, 'total': 3, 'percent': 33},
      ],
    );
    expect(text, contains('إنجازات المهام: 2'));
    expect(text, contains('متوسط التقييمات الذاتية: 50%'));
    expect(text, contains('إنجاز الرياضيات: 1 من 3 (33%) حتى الآن'));
    expect(text, contains('لا يُعد إتقاناً مؤكداً'));
  });
}
