import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_exam_desk_cloud.dart';
import 'package:smart_horizons_academy/features/assessments/academy_exam_studio_screen.dart';

typedef _Row = Map<String, dynamic>;

class _AuthoringServer extends AcademyExamDeskCloud {
  _AuthoringServer(
      {this.role = 'admin',
      this.canReview = true,
      this.conflictOnWrite = false,
      this.emptyFirstPage = false,
      this.status = 'submitted',
      this.editor = 'author',
      this.keyed,
      this.staleKey = false});

  final bool? keyed;
  final bool staleKey;

  final String role, editor;
  final bool canReview, conflictOnWrite, emptyFirstPage;
  String status;
  String title = 'اختبار الجبر';
  int revision = 4;
  final changes = StreamController<ExamDeskIdentity?>.broadcast();
  final writes = <_Row>[];
  final reads = <_Row>[];
  ExamDeskIdentity get identity =>
      (uid: 'viewer', role: role, institutionId: 'org');

  @override
  Stream<ExamDeskIdentity?> identityChanges() async* {
    yield identity;
    yield* changes.stream;
  }

  @override
  Future<_Row> staffCall(
      ExamDeskIdentity identity, String name, _Row fields) async {
    if (name == 'academyExaminationSave') {
      writes.add({...fields});
      if (fields['expectedRevision'] != revision) {
        throw StateError('revision_conflict');
      }
      title = fields['title'] as String;
      status = 'draft';
      return {
        'examId': fields['examId'],
        'status': status,
        'revision': ++revision
      };
    }
    if (name == 'academyExaminationDecision') {
      writes.add({...fields});
      if (conflictOnWrite) {
        status = 'approved';
        revision++;
        throw StateError('revision_conflict');
      }
      if (fields['expectedRevision'] != revision) {
        throw StateError('revision_conflict');
      }
      status = const {
        'submit': 'submitted',
        'approve': 'approved',
        'reject': 'rejected',
        'cancel': 'cancelled'
      }[fields['action']]!;
      return {'examId': 'exam1', 'status': status, 'revision': ++revision};
    }
    if (name != 'academyExaminationStudio') {
      throw StateError('Unexpected $name');
    }
    reads.add({...fields});
    switch (fields['action']) {
      case 'departments':
        if (emptyFirstPage && fields['cursor'] == null) {
          return {'items': [], 'nextCursor': 'page2'};
        }
        return {
          'items': [
            {
              'id': 'math',
              'title': 'قسم الرياضيات',
              'rights': [
                'view',
                'edit',
                if (role == 'admin') 'approve',
              ]
            }
          ],
          'nextCursor': null
        };
      case 'list':
        return {
          'items': [
            {
              'examId': 'exam1',
              'title': title,
              'status': status,
              'revision': revision,
              'editorUid': editor,
              'startAt': '2026-11-20T10:00:00Z'
            }
          ],
          'nextCursor': null
        };
      case 'get':
        return {
          'canReview': canReview,
          'exam': {
            'institutionId': 'org',
            'departmentId': 'math',
            'examId': 'exam1',
            'title': title,
            'status': status,
            'revision': revision,
            'editorUid': editor,
            'examKind': 'quiz',
            'startAt': '2026-11-20T10:00:00Z',
            'endAt': '2026-11-20T11:00:00Z',
            'cohortId': 'c1',
            'courseId': 'alg',
            'resourceId': 'hall1',
            'proctorUids': ['inv1'],
            'outcomeIds': ['sum'],
            if (keyed != null)
              'objectiveKey': {
                'enabled': keyed,
                'revision': 1,
                'digest': 'signed-digest'
              },
            'passPoints': 2,
            'maxPoints': 3,
            'questions': [
              if (keyed == true)
                {
                  'id': 'q1',
                  'kind': 'multiple_choice',
                  'options': ['القيمة الأولى', 'القيمة الثانية'],
                  'stem': 'اختر القيمة',
                  'points': 3,
                  'rubric': null,
                  'outcomeIds': ['sum']
                }
              else
                {
                  'id': 'q1',
                  'stem': 'احسب المجموع',
                  'points': 3,
                  'kind': 'short_answer',
                  'rubric': 'عرض خطوات الجمع',
                  'options': [],
                  'outcomeIds': ['sum']
                }
            ]
          }
        };
      case 'key':
        return {
          'examId': 'exam1',
          'revision': staleKey ? revision - 1 : revision,
          'answerKeys': {'q1': 'القيمة الثانية'}
        };
      case 'resources':
        return {
          'cohorts': [
            {'id': 'c1', 'title': 'الشعبة الأولى', 'courseId': 'alg'}
          ],
          'resources': [
            {'id': 'hall1', 'title': 'القاعة الأولى'}
          ],
          'proctors': [
            {'uid': 'inv1', 'title': 'المراقب'}
          ]
        };
      case 'preview':
        return {
          'maxPoints': 3,
          'questionCount': 1,
          'conflicts': [
            {
              'examId': null,
              'sharedResource': false,
              'sharedCohort': false,
              'sharedProctor': true
            }
          ]
        };
      default:
        throw StateError('Unexpected action');
    }
  }
}

Future<void> _tap(WidgetTester tester, String label) async {
  final findLabel = find.text(label).last;
  await tester.ensureVisible(findLabel);
  await tester.tap(findLabel);
  await tester.pumpAndSettle();
}

Future<void> _start(WidgetTester tester, _AuthoringServer s) async {
  await tester.binding.setSurfaceSize(const Size(430, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  addTearDown(s.changes.close);
  await tester.pumpWidget(MaterialApp(
      home: AcademyExamStudioScreen(identity: s.identity, cloud: s)));
  await tester.pumpAndSettle();
}

Future<void> _paper(WidgetTester tester, _AuthoringServer s) async {
  await _start(tester, s);
  if (s.emptyFirstPage) await _tap(tester, 'عرض المزيد');
  await _tap(tester, 'قسم الرياضيات');
  await _tap(tester, 'اختبار الجبر');
}

void main() {
  testWidgets(
      'a reviewer pages through scoped departments, previews conflicts and approves a specific revision',
      (tester) async {
    final s = _AuthoringServer(emptyFirstPage: true);
    await _paper(tester, s);
    expect(s.reads[1]['cursor'], 'page2');
    await _tap(tester, 'فحص الموعد وتغطية المخرجات');
    expect(find.textContaining('اختبار في قسم آخر'), findsOneWidget);
    expect(s.writes, isEmpty);
    await _tap(tester, 'اعتماد الاختبار');
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await _tap(tester, 'تأكيد القرار');
    expect(s.writes.single, {
      'departmentId': 'math',
      'examId': 'exam1',
      'action': 'approve',
      'expectedRevision': 4
    });
    expect(find.text('فتح جلسات الاختبار'), findsOneWidget);
    expect(find.text('اعتماد الاختبار'), findsNothing);
  });

  testWidgets(
      'prior editor cannot review a submitted paper even with the department approval grant',
      (tester) async {
    final s = _AuthoringServer(canReview: false);
    await _paper(tester, s);
    expect(find.text('اعتماد الاختبار'), findsNothing);
    expect(find.text('إعادة للمؤلف'), findsNothing);
    expect(find.text('بانتظار مراجع مستقل مخوّل بالاعتماد.'), findsOneWidget);
  });

  testWidgets(
      'a reviewer supplies a rejection reason and sees the returned paper',
      (tester) async {
    final s = _AuthoringServer();
    await _paper(tester, s);
    await _tap(tester, 'إعادة للمؤلف');
    final confirm = find.widgetWithText(FilledButton, 'تأكيد القرار');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'أعد توزيع الدرجات');
    await tester.pump();
    await _tap(tester, 'تأكيد القرار');
    expect(s.writes.single['action'], 'reject');
    expect(s.writes.single['reason'], 'أعد توزيع الدرجات');
    expect(find.text('تعديل الورقة'), findsOneWidget);
  });

  testWidgets(
      'a stale independent decision reloads the server state without repeating the write',
      (tester) async {
    final s = _AuthoringServer(conflictOnWrite: true);
    await _paper(tester, s);
    await _tap(tester, 'اعتماد الاختبار');
    await _tap(tester, 'تأكيد القرار');
    expect(s.writes, hasLength(1));
    expect(s.reads.where((r) => r['action'] == 'get'), hasLength(2));
    expect(find.textContaining('تغيّر الإصدار على الخادم'), findsOneWidget);
    expect(find.text('فتح جلسات الاختبار'), findsOneWidget);
  });

  testWidgets(
      'a rejected definition reopens its populated editor and saves a versioned draft',
      (tester) async {
    final s =
        _AuthoringServer(role: 'teacher', status: 'rejected', editor: 'viewer');
    await _paper(tester, s);
    await _tap(tester, 'تعديل الورقة');
    final title = find.byKey(const Key('exam-title'));
    await tester.enterText(title, 'الاختبار المعدل');
    await tester.tap(find.text('حفظ المسودة'));
    await tester.pumpAndSettle();
    expect(s.writes.single['title'], 'الاختبار المعدل');
    expect(s.writes.single['expectedRevision'], 4);
    expect((s.writes.single['questions'] as List).single['rubric'],
        'عرض خطوات الجمع');
    expect(find.text('الاختبار المعدل'), findsOneWidget);
    expect(find.text('إرسال للمراجعة'), findsOneWidget);
  });

  testWidgets('the current editor submits a draft but cannot approve it',
      (tester) async {
    final s =
        _AuthoringServer(role: 'teacher', status: 'draft', editor: 'viewer');
    await _paper(tester, s);
    await _tap(tester, 'إرسال للمراجعة');
    await _tap(tester, 'تأكيد القرار');
    expect(s.writes.single['action'], 'submit');
    expect(find.text('اعتماد الاختبار'), findsNothing);
  });

  testWidgets('account changes clear the open rubric and decision dialog',
      (tester) async {
    final s = _AuthoringServer();
    await _paper(tester, s);
    await _tap(tester, 'إعادة للمؤلف');
    expect(find.text('تأكيد القرار'), findsOneWidget);
    s.changes.add((uid: 'different', role: 'teacher', institutionId: 'org'));
    await tester.pumpAndSettle();
    expect(find.text('تأكيد القرار'), findsNothing);
    expect(find.text('اختبار الجبر'), findsNothing);
    expect(
        find.text('أعد فتح الاستوديو بحساب الموظف المؤسسي.'), findsOneWidget);
    expect(s.writes, isEmpty);
  });

  testWidgets('a student identity cannot discover staff departments',
      (tester) async {
    final s = _AuthoringServer(role: 'student');
    await _start(tester, s);
    expect(s.reads, isEmpty);
    expect(find.text('قسم الرياضيات'), findsNothing);
  });
  testWidgets(
      'independent reviewer reads an exact revision of the key before approving',
      (tester) async {
    final s = _AuthoringServer(keyed: true);
    await _paper(tester, s);
    final approve = find.widgetWithText(FilledButton, 'اعتماد الاختبار');
    expect(tester.widget<FilledButton>(approve).onPressed, isNull);
    expect(s.reads.where((r) => r['action'] == 'key'), isEmpty);
    await _tap(tester, 'مراجعة مفتاح الإجابات');
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(s.reads.last, {
      'action': 'key',
      'departmentId': 'math',
      'examId': 'exam1',
      'expectedRevision': 4
    });
    expect(find.text('الإجابة المعتمدة في المفتاح • القيمة الثانية'),
        findsOneWidget);
    await _tap(tester, 'راجعت مفتاح الإصدار 4');
    expect(tester.widget<FilledButton>(approve).onPressed, isNotNull);
    await _tap(tester, 'اعتماد الاختبار');
    await _tap(tester, 'تأكيد القرار');
    expect(s.writes.single['expectedRevision'], 4);
    expect(s.writes.single.containsKey('answerKeys'), isFalse);
  });

  testWidgets('a mismatched key response leaves the reviewer unable to approve',
      (tester) async {
    final s = _AuthoringServer(keyed: true, staleKey: true);
    await _paper(tester, s);
    await _tap(tester, 'مراجعة مفتاح الإجابات');
    expect(find.textContaining('تعذرت مطابقة المفتاح'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'اعتماد الاختبار'))
            .onPressed,
        isNull);
    expect(s.writes, isEmpty);
  });

  testWidgets(
      'editor must obtain the matching private key before reopening a rejected paper',
      (tester) async {
    final s = _AuthoringServer(
        role: 'teacher',
        editor: 'viewer',
        status: 'rejected',
        keyed: true,
        staleKey: true);
    await _paper(tester, s);
    await _tap(tester, 'تعديل الورقة');
    expect(find.byKey(const Key('exam-title')), findsNothing);
    expect(s.reads.where((r) => r['action'] == 'key'), hasLength(1));
    expect(s.writes, isEmpty);
  });

  testWidgets('an explicitly manual paper needs no private key request',
      (tester) async {
    final s = _AuthoringServer(keyed: false);
    await _paper(tester, s);
    expect(find.text('مراجعة مفتاح الإجابات'), findsNothing);
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'اعتماد الاختبار'))
            .onPressed,
        isNotNull);
    expect(s.reads.where((r) => r['action'] == 'key'), isEmpty);
  });
}
