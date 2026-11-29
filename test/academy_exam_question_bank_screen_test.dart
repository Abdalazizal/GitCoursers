import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_exam_desk_cloud.dart';
import 'package:smart_horizons_academy/features/assessments/exam_question_bank_screen.dart';

typedef _Row = Map<String, dynamic>;
const _identity = (uid: 'teacher', role: 'teacher', institutionId: 'academy');

class _Bank extends AcademyExamDeskCloud {
  final requests = <_Row>[];
  bool stale = false;
  _Row get item => {
        'question': {
          'id': 'q1',
          'kind': 'essay',
          'stem': 'اشرح النتيجة',
          'points': 4,
          'outcomeIds': ['reason'],
          'options': <String>[],
          'rubric': 'وضوح التعليل'
        },
        'status': 'active',
        'revision': 3,
      };

  @override
  Future<_Row> staffCall(
      ExamDeskIdentity identity, String name, _Row fields) async {
    expect(identity, _identity);
    expect(name, 'academyExamQuestionBank');
    expect(fields['departmentId'], 'math');
    requests.add(Map.of(fields));
    if (fields['action'] == 'pick') {
      if (stale) throw StateError('revision_conflict');
      return {
        'items': [item]
      };
    }
    if (fields['search'] == 'reason' && fields['cursor'] == null) {
      return {'items': [], 'nextCursor': 'previous'};
    }
    return {
      'items': [item],
      'nextCursor': null
    };
  }
}

Future<void> _mount(WidgetTester t, _Bank bank,
    {bool picking = false, bool edit = false}) async {
  await t.pumpWidget(MaterialApp(
      home: Scaffold(
          body: Builder(
              builder: (context) => TextButton(
                  onPressed: () async {
                    final selected = await Navigator.of(context)
                        .push<List<_Row>>(MaterialPageRoute(
                            builder: (_) => ExamQuestionBankScreen(
                                cloud: bank,
                                identity: _identity,
                                departmentId: 'math',
                                canEdit: edit,
                                picking: picking)));
                    if (context.mounted && selected != null) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text('picked ${selected.first['id']}')));
                    }
                  },
                  child: const Text('open'))))));
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
      'read-only bank filters server pages and requests the next scanned cursor',
      (t) async {
    final bank = _Bank();
    await _mount(t, bank);
    expect(find.text('سؤال جديد'), findsNothing);
    await t.enterText(find.byType(TextField), 'reason');
    await t.tap(find.byTooltip('بحث'));
    await t.pumpAndSettle();
    expect(find.text('اشرح النتيجة'), findsNothing);
    await t.tap(find.text('عرض المزيد'));
    await t.pumpAndSettle();
    expect(bank.requests.last, {
      'action': 'list',
      'departmentId': 'math',
      'search': 'reason',
      'status': 'active',
      'cursor': 'previous'
    });
    expect(find.text('اشرح النتيجة'), findsOneWidget);
  });

  testWidgets(
      'selecting a bank item verifies the specific revision before inserting it',
      (t) async {
    final bank = _Bank();
    await _mount(t, bank, picking: true);
    await t.tap(find.byType(Checkbox));
    await t.pumpAndSettle();
    await t.tap(find.text('إدراج الأسئلة المحددة (1)'));
    await t.pumpAndSettle();
    expect(bank.requests.last['rows'], [
      {'questionId': 'q1', 'expectedRevision': 3}
    ]);
    expect(find.text('picked q1'), findsOneWidget);
  });

  testWidgets(
      'a stale question never returns an outdated snapshot to the editor',
      (t) async {
    final bank = _Bank()..stale = true;
    await _mount(t, bank, picking: true);
    await t.tap(find.byType(Checkbox));
    await t.pumpAndSettle();
    await t.tap(find.text('إدراج الأسئلة المحددة (1)'));
    await t.pumpAndSettle();
    expect(find.textContaining('تغيّر أحد الأسئلة'), findsOneWidget);
    expect(find.text('picked q1'), findsNothing);
  });
}
