import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_exam_desk_cloud.dart';
import 'package:smart_horizons_academy/features/assessments/academy_exam_desk_screen.dart';

typedef _Row = Map<String, dynamic>;

class _ExamServer extends AcademyExamDeskCloud {
  _ExamServer({required this.actor, required this.records});
  final ExamDeskIdentity actor;
  final Map<String, _Row> records;
  final writes = <_Row>[];
  final suggestionReads = <_Row>[];
  List<_Row> extraQuestions = [];
  _Row? suggestionResult;
  Completer<_Row>? delayedSuggestion;
  StreamController<ExamDeskIdentity?>? accountChanges;
  bool failLookup = false;
  String serverNow = '2026-01-01T12:00:00Z';

  final searches = <_Row>[];

  @override
  Future<_Row> directory(ExamDeskIdentity identity, String action,
      [_Row fields = const {}]) async {
    searches.add({'action': action, ...fields});
    if (action == 'cohorts') {
      if (fields['cursor'] == null) return {'items': [], 'nextCursor': 'page2'};
      return {
        'items': [
          {'id': 'c1', 'title': 'شعبة الهندسة'}
        ],
        'nextCursor': null
      };
    }
    if (action == 'exams') {
      return {
        'items': [
          {'id': 'exam2', 'title': 'اختبار الهندسة'}
        ],
        'nextCursor': null
      };
    }
    return {
      'items': [
        for (final r in records.values)
          {
            'id': r['studentUid'],
            'status': r['status'],
            'revision': r['revision']
          },
      ],
      'nextCursor': null
    };
  }

  @override
  Stream<ExamDeskIdentity?> identityChanges() async* {
    yield actor;
    if (accountChanges != null) yield* accountChanges!.stream;
  }

  @override
  Future<_Row> invoke(ExamDeskIdentity identity, String examId, String action,
      [_Row fields = const {}]) async {
    final uid =
        identity.role == 'student' ? identity.uid : fields['studentUid'];
    if (action == 'view') {
      if (failLookup) throw StateError('unavailable');
      return {
        'role': identity.role,
        'serverNow': serverNow,
        'exam': {
          'examId': examId,
          'title': 'اختبار الجبر',
          'maxPoints': 5,
          'startAt': '2026-01-01T11:00:00Z',
          'endAt': '2026-01-01T13:00:00Z',
          'questions': [
            {
              'id': 'q',
              'stem': 'ناتج جمع عددين صحيحين عدد صحيح',
              'kind': 'true_false',
              'options': <String>[],
              'points': 5
            },
            ...extraQuestions,
          ],
        },
        'attempt': records[uid],
      };
    }
    if (action == 'suggest') {
      suggestionReads.add({'examId': examId, ...fields});
      if (delayedSuggestion != null) return delayedSuggestion!.future;
      return suggestionResult ??
          {
            'examId': examId,
            'studentUid': uid,
            'revision': fields['expectedRevision'],
            'available': true,
            'suggestedMarks': {'q': 5},
            'manualQuestionIds': <String>[],
          };
    }
    writes.add({'action': action, ...fields});
    if (action == 'saveAnswers') {
      records[uid] = {
        ...records[uid]!,
        'revision': (records[uid]!['revision'] as int) + 1,
        'answers': Map<String, dynamic>.from(fields['answers'] as Map)
      };
    }
    if (action == 'submit') {
      records[uid] = {
        ...records[uid]!,
        'revision': 3,
        'status': 'submitted',
        'answers': fields['answers']
      };
    }
    if (action == 'mark') {
      for (final row in fields['rows'] as List) {
        final key = row['studentUid'] as String;
        records[key] = {
          ...records[key]!,
          'revision': 5,
          'status': 'marked',
          'markerUid': actor.uid,
          'marks': row['marks']
        };
      }
    }
    return {'ok': true};
  }
}

_Row _attempt(String uid, String status, int revision) => {
      'studentUid': uid,
      'status': status,
      'revision': revision,
      'answers': {'q': 'false'},
      'official': null,
      'appeal': null,
    };

Future<void> _open(WidgetTester tester, _ExamServer server,
    {String? studentUid}) async {
  await tester.binding.setSurfaceSize(const Size(430, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(
      home: AcademyExamDeskScreen(
          cloud: server, examId: 'exam1', studentUid: studentUid)));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String text) async {
  final label = find.text(text);
  if (label.evaluate().isEmpty) {
    await tester.scrollUntilVisible(label, 240,
        scrollable: find.byType(Scrollable).first);
  }
  final item = label.last;
  await tester.ensureVisible(item);
  await tester.tap(item);
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.labelText == label);

void main() {
  testWidgets(
      'student progress separates local changes from saved answers and updates after save',
      (tester) async {
    final server = _ExamServer(actor: (
      uid: 's1',
      institutionId: 'academy',
      role: 'student'
    ), records: {
      's1': {
        ..._attempt('s1', 'in_progress', 2),
        'answers': <String, String>{},
        'progress': {'total': 1, 'answered': 0, 'remaining': 1, 'percent': 0}
      }
    });
    await _open(tester, server);
    expect(find.text('المجاب عنها: 0 من 1'), findsOneWidget);
    expect(find.text('المحفوظ على الخادم: 0 من 1'), findsOneWidget);
    await _tap(tester, 'صحيح');
    expect(find.text('المجاب عنها: 1 من 1'), findsOneWidget);
    expect(find.text('المحفوظ على الخادم: 0 من 1'), findsOneWidget);
    expect(find.text('توجد تعديلات غير محفوظة'), findsOneWidget);
    await _tap(tester, 'حفظ الإجابات');
    expect(find.text('المحفوظ على الخادم: 1 من 1'), findsOneWidget);
    expect(find.text('توجد تعديلات غير محفوظة'), findsNothing);
    expect(server.writes.single['expectedRevision'], 2);
  });

  testWidgets('staff do not see the student completion card', (tester) async {
    final server = _ExamServer(
        actor: (uid: 't', institutionId: 'academy', role: 'teacher'),
        records: {'s1': _attempt('s1', 'submitted', 3)});
    await _open(tester, server, studentUid: 's1');
    expect(find.text('تقدّم الإجابات'), findsNothing);
  });

  testWidgets(
      'student resumes an attempt and submits the selected choice with its revision',
      (tester) async {
    final server = _ExamServer(
        actor: (uid: 's1', institutionId: 'academy', role: 'student'),
        records: {'s1': _attempt('s1', 'in_progress', 2)});
    await _open(tester, server, studentUid: 'someone_else');
    expect(find.text('معاينة التصحيح الموضوعي'), findsNothing);
    expect(find.byType(ChoiceChip), findsNWidgets(2));
    expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'خطأ'))
            .selected,
        isTrue);
    await _tap(tester, 'صحيح');
    await _tap(tester, 'تسليم الإجابات');
    await _tap(tester, 'تسليم نهائي');
    expect(server.writes, [
      {
        'action': 'submit',
        'expectedRevision': 2,
        'answers': {'q': 'true'}
      },
    ]);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.textContaining('الدرجة الرسمية:'), findsNothing);
  });

  testWidgets(
      'teacher stages two students under one exam and submits a single batch',
      (tester) async {
    final server = _ExamServer(actor: (
      uid: 't',
      institutionId: 'academy',
      role: 'teacher'
    ), records: {
      's1': _attempt('s1', 'submitted', 3),
      's2': _attempt('s2', 'submitted', 4)
    });
    await _open(tester, server, studentUid: 's1');
    final score = _field('الدرجة من 5');
    await tester.ensureVisible(score);
    await tester.enterText(score, '4');
    await _tap(tester, 'إضافة درجات الطالب للدفعة');
    final studentField = _field('معرّف الطالب');
    await tester.ensureVisible(studentField);
    await tester.enterText(studentField, 's2');
    await _tap(tester, 'فتح السجل');
    await tester.ensureVisible(score);
    await tester.enterText(score, '5');
    await _tap(tester, 'إضافة درجات الطالب للدفعة');
    expect(server.writes, isEmpty);
    await _tap(tester, 'حفظ الدفعة وإرسالها للمراجعة');
    await _tap(tester, 'حفظ وإرسال');
    expect(server.writes, [
      {
        'action': 'mark',
        'rows': [
          {
            'studentUid': 's1',
            'expectedRevision': 3,
            'marks': {'q': 4}
          },
          {
            'studentUid': 's2',
            'expectedRevision': 4,
            'marks': {'q': 5}
          },
        ]
      },
    ]);
    expect(find.text('اعتماد الدرجة'), findsNothing);
  });

  testWidgets('reviewer cannot act on another student after a failed lookup',
      (tester) async {
    final server = _ExamServer(actor: (
      uid: 'a',
      institutionId: 'academy',
      role: 'admin'
    ), records: {
      's1': {
        ..._attempt('s1', 'marked', 4),
        'markerUid': 't',
        'marks': {'q': 3}
      }
    });
    await _open(tester, server, studentUid: 's1');
    expect(find.text('اعتماد الدرجة'), findsOneWidget);
    server.failLookup = true;
    await tester.enterText(_field('معرّف الطالب'), 's2');
    await _tap(tester, 'فتح السجل');
    expect(find.text('اعتماد الدرجة'), findsNothing);
    expect(find.text('الطالب: s1'), findsNothing);
    expect(server.writes, isEmpty);
  });
  testWidgets(
      'an appeal keeps its original official score visible while the remark is pending',
      (tester) async {
    final server = _ExamServer(actor: (
      uid: 'a2',
      institutionId: 'academy',
      role: 'admin'
    ), records: {
      's1': {
        ..._attempt('s1', 'marked', 9),
        'markerUid': 't2',
        'marks': {'q': 5},
        'official': {
          'percent': 60,
          'passed': true,
          'revision': 3,
          'markerUid': 't1',
          'reviewerUid': 'a1'
        },
        'appeal': {
          'status': 'recheck_required',
          'referenceRevision': 3,
          'reason': 'يرجى تدقيق الإجابة المسلمة',
          'decisionReason': 'المراجعة الإضافية مطلوبة'
        },
      }
    });
    await _open(tester, server, studentUid: 's1');
    expect(find.text('الدرجة الرسمية: 60٪'), findsOneWidget);
    expect(find.textContaining('التصحيح بعد الاعتراض بانتظار الاعتماد: 5 من 5'),
        findsOneWidget);
    await _tap(tester, 'اعتماد الدرجة');
    await _tap(tester, 'اعتماد');
    expect(server.writes.single,
        {'action': 'approve', 'studentUid': 's1', 'expectedRevision': 9});
  });

  testWidgets(
      'the initial marker reads the reason for return but cannot regrade an upheld appeal',
      (tester) async {
    final server = _ExamServer(actor: (
      uid: 't1',
      institutionId: 'academy',
      role: 'teacher'
    ), records: {
      's1': {
        ..._attempt('s1', 'recheck_required', 8),
        'markReviewNote': 'راجع توزيع نقاط الحل',
        'official': {
          'percent': 60,
          'passed': true,
          'revision': 3,
          'markerUid': 't1',
          'reviewerUid': 'a1'
        },
      }
    });
    await _open(tester, server, studentUid: 's1');
    expect(
        find.text('سبب إرجاع التصحيح: راجع توزيع نقاط الحل'), findsOneWidget);
    expect(_field('الدرجة من 5'), findsNothing);
    expect(find.text('معاينة التصحيح الموضوعي'), findsNothing);
  });
  testWidgets('student opens an approved exam from a later directory page',
      (tester) async {
    final server = _ExamServer(
        actor: (uid: 's1', institutionId: 'academy', role: 'student'),
        records: {});
    await _open(tester, server);
    await _tap(tester, 'اختيار من اختبارات شعبتي');
    await _tap(tester, 'عرض المزيد');
    await _tap(tester, 'شعبة الهندسة');
    await _tap(tester, 'اختبار الهندسة');
    expect(find.text('معرّف الاختبار: exam2'), findsOneWidget);
    expect(find.text('بدء جلسة الاختبار'), findsOneWidget);
    expect(server.searches, [
      {'action': 'cohorts'},
      {'action': 'cohorts', 'cursor': 'page2'},
      {'action': 'exams', 'cohortId': 'c1'},
    ]);
  });

  testWidgets('staff selects a submitted attempt without entering a UID',
      (tester) async {
    final server = _ExamServer(
        actor: (uid: 't', institutionId: 'academy', role: 'teacher'),
        records: {'s3': _attempt('s3', 'submitted', 3)});
    await _open(tester, server);
    await _tap(tester, 'اختيار طالب من المحاولات');
    await _tap(tester, 's3');
    expect(find.text('الطالب: s3'), findsOneWidget);
    expect(_field('الدرجة من 5'), findsOneWidget);
    expect(server.searches, [
      {'action': 'attempts', 'examId': 'exam1'}
    ]);
  });
  testWidgets(
      'an expired saved attempt remains visible and cannot be submitted at the end instant',
      (tester) async {
    final server = _ExamServer(
        actor: (uid: 's1', institutionId: 'academy', role: 'student'),
        records: {'s1': _attempt('s1', 'in_progress', 2)})
      ..serverNow = '2026-01-01T13:00:00Z';
    await _open(tester, server);
    expect(find.textContaining('انتهت المدة دون تسليم'), findsOneWidget);
    expect(find.text('الإجابة: خطأ'), findsOneWidget);
    expect(find.text('تسليم الإجابات'), findsNothing);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(server.writes, isEmpty);
  });

  testWidgets(
      'previews fill empty marks, preserve manual scores, and require consent for replacement',
      (tester) async {
    final server = _ExamServer(
        actor: (uid: 't', institutionId: 'academy', role: 'teacher'),
        records: {'s1': _attempt('s1', 'submitted', 3)})
      ..extraQuestions = [
        {
          'id': 'choice',
          'stem': 'اختر القيمة',
          'kind': 'multiple_choice',
          'options': ['أ', 'ب'],
          'points': 6
        },
        {
          'id': 'essay',
          'stem': 'اشرح حلك',
          'kind': 'essay',
          'options': [],
          'points': 8
        },
      ]
      ..suggestionResult = {
        'examId': 'exam1',
        'studentUid': 's1',
        'revision': 3,
        'available': true,
        'suggestedMarks': {'q': 5, 'choice': 0},
        'manualQuestionIds': ['essay']
      };
    await _open(tester, server, studentUid: 's1');
    await tester.binding.setSurfaceSize(const Size(430, 1800));
    await tester.pumpAndSettle();
    Finder score(int points) => _field('الدرجة من $points');
    String value(int points) =>
        tester.widget<TextField>(score(points)).controller!.text;
    await tester.enterText(score(5), '2');
    await tester.enterText(score(8), '3');
    await _tap(tester, 'معاينة التصحيح الموضوعي');
    expect(server.suggestionReads, [
      {'examId': 'exam1', 'studentUid': 's1', 'expectedRevision': 3}
    ]);
    expect([value(5), value(6), value(8)], ['2', '', '3']);
    await _tap(tester, 'تعبئة الدرجات الفارغة');
    expect([value(5), value(6), value(8)], ['2', '0', '3']);
    await _tap(tester, 'استبدال الدرجات المختلفة');
    await _tap(tester, 'رجوع');
    expect(value(5), '2');
    await _tap(tester, 'استبدال الدرجات المختلفة');
    await _tap(tester, 'استبدال الدرجات');
    expect([value(5), value(6), value(8)], ['5', '0', '3']);
    await tester.enterText(score(5), '4');
    expect(server.writes, isEmpty);
    expect(find.text('حفظ الدفعة وإرسالها للمراجعة'), findsNothing);
    await _tap(tester, 'إضافة درجات الطالب للدفعة');
    expect(server.writes, isEmpty);
    await _tap(tester, 'حفظ الدفعة وإرسالها للمراجعة');
    await _tap(tester, 'حفظ وإرسال');
    expect(server.writes.single['rows'], [
      {
        'studentUid': 's1',
        'expectedRevision': 3,
        'marks': {'q': 4, 'choice': 0, 'essay': 3}
      },
    ]);
  });

  testWidgets('legacy and mismatched suggestions keep recheck scores editable',
      (tester) async {
    final server = _ExamServer(actor: (
      uid: 't2',
      institutionId: 'academy',
      role: 'teacher'
    ), records: {
      's1': {
        ..._attempt('s1', 'recheck_required', 6),
        'official': {
          'percent': 40,
          'passed': false,
          'revision': 3,
          'markerUid': 't1',
          'reviewerUid': 'a1'
        },
        'marks': {'q': 2},
      }
    })
      ..suggestionResult = {
        'examId': 'exam1',
        'studentUid': 's1',
        'revision': 6,
        'available': false,
        'suggestedMarks': {},
        'manualQuestionIds': ['q']
      };
    await _open(tester, server, studentUid: 's1');
    await _tap(tester, 'معاينة التصحيح الموضوعي');
    expect(find.textContaining('لا تتوفر درجات مقترحة'), findsOneWidget);
    expect(find.text('الدرجة الرسمية: 40٪'), findsOneWidget);
    for (final invalid in [
      {'revision': 5},
      {'studentUid': 'another'},
      {
        'available': true,
        'suggestedMarks': {'q': 4},
        'manualQuestionIds': []
      },
      {'manualQuestionIds': <String>[]},
    ]) {
      final before = server.suggestionResult!;
      server.suggestionResult = {...before, ...invalid};
      await _tap(tester, 'معاينة التصحيح الموضوعي');
      expect(
          find.textContaining('تعذّر مطابقة اقتراح التصحيح'), findsOneWidget);
      expect(find.text('تعبئة الدرجات الفارغة'), findsNothing);
      expect(tester.widget<TextField>(_field('الدرجة من 5')).controller!.text,
          '2');
      server.suggestionResult = before;
    }
    expect(server.writes, isEmpty);
  });

  testWidgets(
      'a delayed suggestion is discarded after the staff identity changes',
      (tester) async {
    final changes = StreamController<ExamDeskIdentity?>.broadcast();
    addTearDown(changes.close);
    final delayed = Completer<_Row>();
    final server = _ExamServer(
        actor: (uid: 't', institutionId: 'academy', role: 'teacher'),
        records: {'s1': _attempt('s1', 'submitted', 3)})
      ..accountChanges = changes
      ..delayedSuggestion = delayed;
    await _open(tester, server, studentUid: 's1');
    final preview = find.text('معاينة التصحيح الموضوعي');
    await tester.ensureVisible(preview);
    await tester.tap(preview);
    await tester.pump();
    changes.add((uid: 's2', role: 'student', institutionId: 'academy'));
    await tester.pump();
    delayed.complete({
      'examId': 'exam1',
      'studentUid': 's1',
      'revision': 3,
      'available': true,
      'suggestedMarks': {'q': 5},
      'manualQuestionIds': <String>[]
    });
    await tester.pumpAndSettle();
    expect(find.text('اختيار من اختبارات شعبتي'), findsOneWidget);
    expect(find.text('تعبئة الدرجات الفارغة'), findsNothing);
    expect(find.textContaining('اقتراحات الخادم'), findsNothing);
    expect(find.text('الطالب: s1'), findsNothing);
    expect(server.writes, isEmpty);
  });
}
