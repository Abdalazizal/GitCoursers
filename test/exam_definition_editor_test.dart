import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/assessments/exam_definition_editor.dart';
import 'package:smart_horizons_academy/features/assessments/exam_question_editor.dart'
    show examQuestionIssue, parseExamPoints;

typedef _Row = Map<String, dynamic>;

const _resources = {
  'cohorts': [
    {'id': 'cohort1', 'title': 'الشعبة الأولى', 'courseId': 'track1'}
  ],
  'resources': [
    {'id': 'room1', 'title': 'قاعة العلوم'}
  ],
  'proctors': [
    {'uid': 'teacher1', 'title': 'المراقب الأول'}
  ],
};

_Row _question(String id, {String kind = 'true_false'}) => {
      'id': id,
      'kind': kind,
      'stem': 'نص السؤال $id',
      'points': 2,
      'outcomeIds': ['LO_1'],
      'options': kind == 'multiple_choice' ? ['أ', 'ب'] : <String>[],
      'rubric': ['short_answer', 'essay', 'practical'].contains(kind)
          ? 'خطوات الحل'
          : null,
    };

_Row _draft() => {
      'examId': 'exam1',
      'departmentId': 'dept1',
      'title': 'اختبار الفيزياء',
      'cohortId': 'cohort1',
      'courseId': 'track1',
      'resourceId': 'room1',
      'passPoints': 1,
      'startAt': '2026-11-21T09:00:00.000Z',
      'endAt': '2026-11-21T10:00:00.000Z',
      'proctorUids': ['teacher1'],
      'questions': [_question('q1')],
      'examKind': 'midterm',
      'outcomeIds': ['LO_1', 'LO_legacy'],
      'revision': 7,
    };

Future<void> _open(
  WidgetTester tester, {
  _Row? initial,
  Future<void> Function(_Row)? save,
  Future<_Row> Function(_Row)? preview,
  Future<List<_Row>> Function()? bank,
  Future<_Row> Function(String, String, String)? slots,
  Map<String, String>? initialKeys,
}) async {
  await tester.binding.setSurfaceSize(const Size(420, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(
      home: Builder(
          builder: (context) => Scaffold(
              body: TextButton(
                  child: const Text('فتح'),
                  onPressed: () => Navigator.push<bool>(
                      context,
                      MaterialPageRoute<bool>(
                          builder: (_) => ExamDefinitionEditor(
                              initial: initial,
                              departmentId: 'dept1',
                              resources: _resources,
                              loadSlots: slots,
                              initialAnswerKeys: initialKeys,
                              pickBankQuestions: bank ?? () async => [],
                              preview: preview ?? (_) async => {},
                              save: save ?? (_) async {}))))))));
  await tester.tap(find.text('فتح'));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  expect(f.hitTestable(), findsOneWidget);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  test(
      'all five question formats validate against their scoring and answer fields',
      () {
    for (final kind in [
      'multiple_choice',
      'true_false',
      'short_answer',
      'essay',
      'practical'
    ]) {
      expect(examQuestionIssue(_question('q', kind: kind)), isNull);
    }
    expect(
        examQuestionIssue({
          ..._question('q', kind: 'multiple_choice'),
          'options': ['أ', ' أ ']
        }),
        isNotNull);
    expect(
        examQuestionIssue({..._question('q', kind: 'practical'), 'rubric': ''}),
        isNotNull);
    expect(examQuestionIssue({..._question('q'), 'points': 1001}), isNotNull);
    expect(examQuestionIssue(_question('__name__')), isNotNull);
    expect(parseExamPoints('١٥'), 15);
    expect(parseExamPoints('۱۲'), 12);
    expect(parseExamPoints('0x10'), isNull);
    expect(
        examQuestionIssue({..._question('q'), 'outcomeIds': []},
            requireOutcome: true),
        isNotNull);
  });

  testWidgets(
      'saving a changed historical draft keeps its original revision, timestamps and outcomes',
      (tester) async {
    _Row? saved;
    await _open(tester, initial: _draft(), save: (value) async {
      saved = value;
    });
    await tester.enterText(
        find.byKey(const Key('exam-title')), 'اختبار الفيزياء المعدل');
    await _tap(tester, find.text('حفظ المسودة'));
    expect(saved?['expectedRevision'], 7);
    expect(saved?['examId'], 'exam1');
    expect(saved!.containsKey('answerKeys'), isFalse);
    expect(saved?['title'], 'اختبار الفيزياء المعدل');
    expect(saved?['startAt'], '2026-11-21T09:00:00.000Z');
    expect(saved?['courseId'], 'track1');
    expect(saved?['outcomeIds'], containsAll(['LO_1', 'LO_legacy']));
  });

  testWidgets('invalid pass policy stops submission before the server call',
      (tester) async {
    var calls = 0;
    await _open(tester, initial: _draft(), save: (_) async {
      calls++;
    });
    await tester.enterText(find.byKey(const Key('exam-pass')), '6');
    await _tap(tester, find.text('حفظ المسودة'));
    expect(calls, 0);
    expect(find.textContaining('حدد درجة اجتياز'), findsOneWidget);
  });

  testWidgets(
      'bank snapshots stay detached and repeated question IDs are skipped',
      (tester) async {
    final shared = _question('q2', kind: 'multiple_choice');
    _Row? checked;
    await _open(tester,
        initial: _draft(),
        bank: () async => [_question('q1'), shared],
        preview: (paper) async {
          checked = paper;
          return {
            'maxPoints': 4,
            'questionCount': 2,
            'conflicts': [
              {'examId': 'exam2', 'sharedResource': true}
            ]
          };
        });
    await _tap(tester, find.text('اختيار من بنك الأسئلة'));
    (shared['options'] as List)[0] = 'تعديل خارجي';
    await _tap(tester, find.text('فحص الجدول'));
    expect((checked!['questions'] as List).map((q) => q['id']), ['q1', 'q2']);
    expect(checked!['questions'][1]['options'], ['أ', 'ب']);
    expect(find.textContaining('exam2 • القاعة'), findsOneWidget);
  });

  testWidgets(
      'an outdated draft stays visible and cannot overwrite the new revision',
      (tester) async {
    var calls = 0;
    await _open(tester, initial: _draft(), save: (_) async {
      calls++;
      throw StateError('revision_conflict');
    });
    await tester.enterText(find.byKey(const Key('exam-title')), 'نسختي');
    await _tap(tester, find.text('حفظ المسودة'));
    expect(calls, 1);
    expect(find.textContaining('تغيّر إصدار الاختبار'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'حفظ المسودة'))
            .onPressed,
        isNull);
    expect(
        tester
            .widget<TextField>(find.byKey(const Key('exam-title')))
            .controller!
            .text,
        'نسختي');
  });

  testWidgets('retired room remains identifiable on an old definition',
      (tester) async {
    await _open(tester, initial: {..._draft(), 'resourceId': 'retired_room'});
    expect(find.textContaining('retired_room • لم يعد متاحًا'), findsOneWidget);
  });

  testWidgets(
      'editing a bank question keeps the teacher input if the first save fails',
      (tester) async {
    _Row? stored;
    var calls = 0;
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (ctx) => Scaffold(
                body: TextButton(
                    child: const Text('فتح السؤال'),
                    onPressed: () async {
                      stored = await editExamQuestion(ctx,
                          initial: _question('q1', kind: 'essay'),
                          requireOutcome: true, persist: (q) async {
                        calls++;
                        if (calls == 1) throw StateError('unavailable');
                      });
                    })))));
    await _tap(tester, find.text('فتح السؤال'));
    await tester.enterText(
        find.byKey(const Key('question-stem')), 'نص السؤال المعدل');
    await _tap(tester, find.text('حفظ في البنك'));
    expect(stored, isNull);
    expect(find.textContaining('تعذر حفظ سؤال البنك'), findsOneWidget);
    expect(
        tester
            .widget<TextField>(find.byKey(const Key('question-stem')))
            .controller!
            .text,
        'نص السؤال المعدل');
    await _tap(tester, find.text('حفظ في البنك'));
    expect(stored?['stem'], 'نص السؤال المعدل');
    expect(stored?['rubric'], 'خطوات الحل');
    expect(calls, 2);
  });

  testWidgets(
      'moving a question changes the stored order without changing its identifier',
      (tester) async {
    final draft = _draft()..['questions'] = [_question('q1'), _question('q2')];
    _Row? saved;
    await _open(tester, initial: draft, save: (p) async {
      saved = p;
    });
    final button = find.byTooltip('تقديم السؤال 2');
    await tester.scrollUntilVisible(button, 160,
        scrollable: find.byType(Scrollable).first);
    await _tap(tester, button);
    await _tap(tester, find.text('حفظ المسودة'));
    expect((saved!['questions'] as List).map((q) => q['id']), ['q2', 'q1']);
  });

  testWidgets(
      'a teacher loads another week and applies the institutional room and UTC lesson instants',
      (tester) async {
    _Row? saved;
    final ranges = <String>[];
    await _open(tester, initial: {..._draft(), 'resourceId': 'old_room'},
        save: (p) async {
      saved = p;
    }, slots: (cohort, from, to) async {
      expect(cohort, 'cohort1');
      ranges.add(from);
      expect(DateTime.parse(to).difference(DateTime.parse(from)).inDays, 6);
      return {
        'timeZone': 'Asia/Aden',
        'items': [
          if (ranges.length == 2)
            {
              'sessionId': 's1',
              'cohortId': cohort,
              'resourceId': 'room1',
              'date': from,
              'startMinute': 555,
              'endMinute': 600,
              'startAt': '${from}T06:15:00.000Z',
              'endAt': '${from}T07:00:00.000Z'
            },
        ]
      };
    });
    await _tap(tester, find.text('اختيار حصة من الجدول'));
    expect(find.textContaining('لا توجد حصص متاحة في هذه الفترة.'),
        findsOneWidget);
    await _tap(tester, find.byTooltip('سبعة أيام تالية'));
    expect(
        DateTime.parse(ranges.last)
            .difference(DateTime.parse(ranges.first))
            .inDays,
        7);
    expect(find.textContaining('Asia/Aden'), findsOneWidget);
    expect(find.textContaining('09:15 – 10:00'), findsOneWidget);
    await _tap(tester, find.text('قاعة العلوم'));
    await _tap(tester, find.text('حفظ المسودة'));
    expect(saved?['startAt'], '${ranges.last}T06:15:00.000Z');
    expect(saved?['endAt'], '${ranges.last}T07:00:00.000Z');
    expect(saved?['resourceId'], 'room1');
    expect(saved?['expectedRevision'], 7);
  });

  testWidgets(
      'keyed paper persists exact answers and excludes the key from a scheduling preview',
      (tester) async {
    _Row? saved, previewed;
    await _open(tester, initial: {
      ..._draft(),
      'objectiveKey': {'enabled': true}
    }, initialKeys: {
      'q1': 'false'
    }, save: (p) async {
      saved = p;
    }, preview: (p) async {
      previewed = p;
      return {'conflicts': [], 'maxPoints': 2, 'questionCount': 1};
    });
    await _tap(tester, find.text('فحص الجدول'));
    expect(previewed!.containsKey('answerKeys'), isFalse);
    expect(previewed!['questions'][0].containsKey('answerKeys'), isFalse);
    await _tap(tester, find.text('حفظ المسودة'));
    expect(saved?['answerKeys'], {'q1': 'false'});
  });

  testWidgets('a keyed paper can explicitly return to manual marking',
      (tester) async {
    _Row? saved;
    await _open(tester, initial: {
      ..._draft(),
      'objectiveKey': {'enabled': true}
    }, initialKeys: {
      'q1': 'true'
    }, save: (p) async {
      saved = p;
    });
    await _tap(tester, find.byKey(const Key('exam-key-toggle')));
    await _tap(tester, find.text('حفظ المسودة'));
    expect(saved!.containsKey('answerKeys'), isTrue);
    expect(saved!['answerKeys'], isEmpty);
  });

  testWidgets(
      'adding a bank question requires an explicit correct choice before saving the key',
      (tester) async {
    _Row? saved;
    await _open(tester,
        initial: {
          ..._draft(),
          'objectiveKey': {'enabled': true}
        },
        initialKeys: {'q1': 'true'},
        bank: () async => [_question('q2', kind: 'multiple_choice')],
        save: (p) async {
          saved = p;
        });
    await _tap(tester, find.text('اختيار من بنك الأسئلة'));
    await _tap(tester, find.text('حفظ المسودة'));
    expect(saved, isNull);
    expect(find.textContaining('حدد إجابة صحيحة لكل سؤال'), findsOneWidget);
    final card = find.byKey(const ValueKey('q2'));
    await tester.scrollUntilVisible(card, 240,
        scrollable: find.byType(Scrollable).first);
    await _tap(
        tester,
        find.descendant(
            of: card, matching: find.byType(DropdownButton<String>)));
    await _tap(tester, find.text('ب').last);
    await _tap(tester, find.text('حفظ المسودة'));
    expect(saved!['answerKeys'], {'q1': 'true', 'q2': 'ب'});
    expect(saved!['questions'][1].containsKey('answerKeys'), isFalse);
  });

  testWidgets(
      'a keyed draft with an absent or mismatched private response stays locked',
      (tester) async {
    await _open(tester, initial: {
      ..._draft(),
      'objectiveKey': {'enabled': true}
    }, initialKeys: {
      'q1': 'unknown'
    });
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'حفظ المسودة'))
            .onPressed,
        isNull);
    expect(find.textContaining('تعذر تحميل مفتاح هذا الإصدار'), findsOneWidget);
  });
}
