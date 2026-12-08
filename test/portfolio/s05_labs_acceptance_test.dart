// Acceptance tests for portfolio systems section_05_item_01 .. _08 (labs).
// Each group names the system and the acceptance line it proves.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/labs/code_solutions.dart';
import 'package:smart_horizons_academy/core/labs/lab_challenges.dart';
import 'package:smart_horizons_academy/core/labs/lab_practice.dart';
import 'package:smart_horizons_academy/core/labs/lab_workflow.dart';
import 'package:smart_horizons_academy/core/labs/network_topology.dart';
import 'package:smart_horizons_academy/core/labs/py_trace.dart';
import 'package:smart_horizons_academy/core/labs/terminal_simulator.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/labs/lab_workspace_screen.dart';

import '../support/widget_hive.dart';

final at = DateTime.utc(2026, 12, 8, 9);

Map<String, dynamic> plan() => LabPlans.create(
    id: 'plan1',
    title: 'عنونة شبكة صغيرة',
    lessonId: 'les1',
    lessonTitle: 'درس العنونة',
    skillId: 'sk1',
    skillTitle: 'مهارة تقسيم الشبكات',
    objective: 'يقسم الطالب شبكة /24',
    steps: LabPlans.parseSteps(
        'احسب القناع | 192.168.1.0/26 | 255.255.255.192 | القناع صحيح\n'
        'عدّد المضيفين | /26 | 62 مضيفًا | العدد صحيح'),
    now: at);

/// Source files under [dir] that import anything able to leave the process.
List<String> outsideReach(String dir) => [
      for (final f in Directory(dir).listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart'))
          for (final line in f.readAsLinesSync())
            if (RegExp(
                    r'''^import\s+['"](dart:io|dart:ffi|dart:isolate|package:http/|package:dio/|package:web_socket)''')
                .hasMatch(line.trim()))
              '${f.path}: $line'
    ];

void main() {
  group('section_05_item_01 محرر الأكواد: تشغيل معزول وحفظ الحلول', () {
    test('the tracer never imports a module and stops an endless loop', () {
      final imported = PyTrace.run('import os\nos.system("ls")');
      expect(imported.ok, isFalse);
      expect(imported.error, contains('الاستيراد غير مدعوم'));
      expect(imported.output, isEmpty);
      final loop = PyTrace.run('while True:\n    pass', maxSteps: 5);
      expect(loop.ok, isFalse);
      expect(loop.steps.length, lessThanOrEqualTo(5));
    });

    test('a saved solution is validated, kept, and never deleted while active',
        () {
      final row = CodeSolutions.create(
          id: 's1', title: 'حل', language: 'python', text: 'print(1)', at: at);
      final saved = CodeSolutions.add(const [], row);
      expect(() => CodeSolutions.add(saved, row), throwsFormatException);
      expect(() => CodeSolutions.remove(saved, 's1'), throwsFormatException);
      expect(saved.single['text'], 'print(1)');
    });

    test('no lab module can reach the host: no files, sockets or processes',
        () {
      expect(outsideReach('lib/core/labs'), isEmpty);
    });
  });

  group('section_05_item_02 مختبر الشبكات: طوبولوجيا وعناوين وتقييم الحزم', () {
    test('invalid addresses are refused and delivery follows the topology', () {
      expect(Ipv4.parse('10.0.0.256'), isNull);
      expect(() => Subnet.of('10.0.0.1', 33), throwsArgumentError);
      final direct = NetworkTopology.sample()
          .evaluate(from: 'A', to: 'B', packetBytes: 1500, processingMs: 0);
      final routed = NetworkTopology.sample()
          .evaluate(from: 'A', to: 'C', packetBytes: 1500, processingMs: 0);
      expect(direct.path, ['A', 'B']);
      expect(routed.path, ['A', 'R', 'C']);
      expect(routed.totalMs, greaterThan(direct.totalMs));
    });
  });

  group('section_05_item_03 محاكي الطرفية: جلسة محدودة وملفات محاكاة', () {
    test('host paths and unknown commands are refused; the budget is enforced',
        () {
      final session =
          TerminalSession(stepTitles: const ['أ'], completedSteps: () => 0);
      expect(session.run('cat /etc/passwd'), contains('لا وصول'));
      expect(session.run('cat ../secret'), contains('لا وصول'));
      expect(session.run('rm -rf /'), contains('أمر غير مدعوم'));
      for (var i = 0; i < TerminalSession.maxCommands; i++) {
        session.run('ls');
      }
      expect(session.run('ls'), contains('انتهت الجلسة'));
    });
  });

  group('section_05_item_04 التحديات: سيناريو وتلميحات ووقت واختبارات قبول',
      () {
    test('an authored challenge keeps its lesson, skill and rubric', () {
      const c = LabChallenge(
          id: 'ch1',
          title: 'قسّم الشبكة',
          scenario: 'لديك شبكة /24 تحتاج أربع شبكات فرعية.',
          level: 'intermediate',
          hints: ['استخدم /26'],
          timeLimitMinutes: 20,
          acceptanceTests: ['أربع شبكات', 'لا تداخل'],
          lessonId: 'les1',
          skillId: 'sk1',
          rubric: [
            {'id': 'c1', 'title': 'صحة التقسيم', 'points': 6},
            {'id': 'c2', 'title': 'التوثيق', 'points': 4},
          ],
          sample: false);
      expect(LabChallengeStore.validate(c), isEmpty);
      final back =
          LabChallengeStore.fromRow(LabChallengeStore.toRow(c, now: at));
      expect(back.sample, isFalse);
      expect(back.lessonId, 'les1');
      expect(back.skillId, 'sk1');
      expect(back.rubric.map((r) => r['points']), [6, 4]);
      expect(LabChallenges.hintAt(back, 0), 'استخدم /26');
      expect(LabChallenges.hintAt(back, 1), isNull);
    });

    test('the self-check explains what is open and never claims a pass', () {
      const c = LabChallenge(
          id: 'ch1',
          title: 't',
          scenario: 's',
          level: 'beginner',
          hints: [],
          timeLimitMinutes: 10,
          acceptanceTests: ['أ', 'ب']);
      final partial = LabChallenges.explain(c, {0});
      expect(partial.unmet, ['ب']);
      final full = LabChallenges.explain(c, {0, 1});
      expect(full.text, contains('بانتظار مراجعة المعلم'));
      expect(() => LabChallenges.explain(c, {5}), throwsFormatException);
      expect(
          LabChallengeStore.validate(const LabChallenge(
              id: 'x',
              title: 't',
              scenario: 's',
              level: 'beginner',
              hints: [],
              timeLimitMinutes: 10,
              acceptanceTests: ['أ'],
              rubric: [
                {'id': 'c1', 'title': 'بلا نقاط', 'points': 0}
              ])),
          isNotEmpty);
    });
  });

  group(
      'section_05_item_05 خطوات التدريب: خطوات ومدخلات ومشاهدات وأدلة ومعايير',
      () {
    test('a plan without a lesson, a skill or a success criterion is refused',
        () {
      Map<String, dynamic> make(
              {String lesson = 'les1',
              String skill = 'sk1',
              String steps = 'خطوة | مدخل | متوقع | معيار'}) =>
          LabPlans.create(
              id: 'p',
              title: 't',
              lessonId: lesson,
              lessonTitle: 'l',
              skillId: skill,
              skillTitle: 's',
              objective: '',
              steps: LabPlans.parseSteps(steps),
              now: at);
      expect(
          () => make(lesson: ''),
          throwsA(isA<FormatException>().having(
              (e) => e.message, 'message', 'اربط الخطة بدرس من المنهج')));
      expect(
          () => make(skill: ''),
          throwsA(isA<FormatException>().having(
              (e) => e.message, 'message', 'اربط الخطة بالمهارة المستهدفة')));
      expect(() => make(steps: 'خطوة | مدخل | متوقع'), throwsFormatException);
      expect(make()['revision'], 1);
    });

    test('every execution carries the plan lesson and skill to the log', () {
      final p = plan();
      final step = LabPlans.steps(p).first;
      expect(
          () => LabPlans.execution(
              plan: p, step: step, id: 'a1', outcome: 'passed', at: at),
          throwsFormatException,
          reason: 'a pass needs what was observed');
      final row = LabPlans.execution(
          plan: p,
          step: step,
          id: 'a1',
          outcome: 'passed',
          at: at,
          observation: 'القناع 255.255.255.192',
          evidence: 'لقطة الحاسبة');
      final log = LabWorkflow.recordAttempt(const [], row);
      expect(log.single['lessonId'], 'les1');
      expect(log.single['skillId'], 'sk1');
      expect(log.single['planId'], 'plan1');
      expect(log.single['input'], '192.168.1.0/26');
      expect(log.single['evidence'], 'لقطة الحاسبة');
      expect(LabPlans.nextStep(p, log)!['id'], 'step_2');
    });
  });

  group(
      'section_05_item_06 رفع الحلول: يمكن إثبات وقت التسليم دون كشف ملفات طالب لآخر',
      () {
    final file = Uint8List.fromList(utf8.encode('print("حل")'));

    test('the fingerprint proves the time and content and detects tampering',
        () {
      final row = LabSubmissions.create(
          id: 'sub1',
          challengeId: 'ch1',
          text: 'حلي',
          at: at,
          existing: const [],
          attachmentName: 'C:\\Users\\student\\solution.py',
          attachmentBytes: file);
      expect(LabSubmissions.verify(row), isTrue);
      expect((row['attachment'] as Map)['fileName'], 'solution.py');
      expect(LabSubmissions.verify({...row, 'text': 'حل آخر'}), isFalse);
      expect(
          LabSubmissions.verify(
              {...row, 'submittedAt': '2026-12-01T00:00:00Z'}),
          isFalse);
      final swapped = {
        ...row,
        'attachment': {
          ...(row['attachment'] as Map),
          'encoded': base64Encode(utf8.encode('شيء آخر'))
        }
      };
      expect(LabSubmissions.verify(swapped), isFalse);
      // Review does not break the proof.
      expect(
          LabSubmissions.verify(
              LabSubmissions.withState(row, 'approved', at: at, by: 'teacher')),
          isTrue);
    });

    test('the receipt proves the submission without the solution or the file',
        () {
      final row = LabSubmissions.create(
          id: 'sub1',
          challengeId: 'ch1',
          text: 'نص الحل السري',
          at: at,
          existing: const [],
          attachmentName: 'solution.py',
          attachmentBytes: file);
      final receipt = LabSubmissions.receipt(row);
      expect(receipt, contains(row['sha256']));
      expect(receipt, contains('2026-12-08T09:00:00.000Z'));
      expect(receipt, isNot(contains('نص الحل السري')));
      expect(receipt, isNot(contains((row['attachment'] as Map)['encoded'])));
    });

    test('resubmission: refused while pending, versioned after a revision', () {
      final first = LabSubmissions.create(
          id: 'sub1',
          challengeId: 'ch1',
          text: 'v1',
          at: at,
          existing: const []);
      expect(
          () => LabSubmissions.create(
              id: 'sub2',
              challengeId: 'ch1',
              text: 'v2',
              at: at,
              existing: [first]),
          throwsFormatException);
      final revised = LabSubmissions.withState(first, 'needs_revision',
          at: at, by: 'teacher');
      final second = LabSubmissions.create(
          id: 'sub2',
          challengeId: 'ch1',
          text: 'v2',
          at: at.add(const Duration(hours: 1)),
          existing: [revised]);
      expect(second['version'], 2);
      expect(second['previousId'], 'sub1');
      expect((revised['history'] as List).map((h) => h['state']),
          [LabWorkflow.pendingReview, 'needs_revision']);
      expect(
          () => LabSubmissions.create(
              id: 'sub3',
              challengeId: 'ch1',
              text: 'x',
              at: at,
              existing: const [],
              attachmentName: 'run.exe',
              attachmentBytes: file),
          throwsFormatException);
    });
  });

  group('section_05_item_07 تقييم المشاريع: معايير ومراجعة وتصحيح بنسخ', () {
    final criteria = [
      {'id': 'c1', 'title': 'صحة الحل', 'points': 6},
      {'id': 'c2', 'title': 'التوثيق', 'points': 4},
    ];
    Map<String, dynamic> pending() => LabSubmissions.create(
        id: 'sub1', challengeId: 'ch1', text: 'حل', at: at, existing: const []);

    test('lost points need a reason and a partial score needs next steps', () {
      expect(
          () => LabRubric.evaluate(
              criteria: criteria,
              scores: {
                'c1': (points: 6, reason: ''),
                'c2': (points: 2, reason: '')
              },
              improvementSteps: const ['أضف تعليقات'],
              reviewerId: 'teacher',
              decision: 'approved',
              at: at),
          throwsFormatException);
      expect(
          () => LabRubric.evaluate(
              criteria: criteria,
              scores: {
                'c1': (points: 6, reason: ''),
                'c2': (points: 2, reason: 'التوثيق ناقص')
              },
              improvementSteps: const [],
              reviewerId: 'teacher',
              decision: 'approved',
              at: at),
          throwsFormatException);
      expect(
          () => LabRubric.evaluate(
              criteria: criteria,
              scores: {
                'c1': (points: 6, reason: ''),
                'c2': (points: 4, reason: '')
              },
              improvementSteps: const [],
              reviewerId: '',
              decision: 'approved',
              at: at),
          throwsFormatException,
          reason: 'a person is always named on the evaluation');
    });

    test('a correction keeps the earlier evaluation and is explained', () {
      final first = LabRubric.evaluate(
          criteria: criteria,
          scores: {
            'c1': (points: 6, reason: ''),
            'c2': (points: 2, reason: 'التوثيق ناقص')
          },
          improvementSteps: const ['وثّق الدوال'],
          reviewerId: 'teacher',
          decision: 'needs_revision',
          at: at);
      final reviewed = LabRubric.apply(pending(), first);
      expect(reviewed['state'], 'needs_revision');
      final lines = LabRubric.explainForStudent(reviewed);
      expect(lines.first, contains('8 من 10'));
      expect(lines, contains('التوثيق: 2/4 — التوثيق ناقص'));
      expect(lines, contains('• وثّق الدوال'));

      final fix = LabRubric.evaluate(
          criteria: criteria,
          scores: {
            'c1': (points: 6, reason: ''),
            'c2': (points: 4, reason: '')
          },
          improvementSteps: const [],
          reviewerId: 'supervisor',
          decision: 'approved',
          at: at.add(const Duration(days: 1)));
      expect(() => LabRubric.apply(reviewed, fix), throwsStateError,
          reason: 'a reviewed submission is only corrected with a reason');
      final corrected = LabRubric.apply(
          reviewed,
          LabRubric.evaluate(
              criteria: criteria,
              scores: {
                'c1': (points: 6, reason: ''),
                'c2': (points: 4, reason: '')
              },
              improvementSteps: const [],
              reviewerId: 'supervisor',
              decision: 'approved',
              at: at.add(const Duration(days: 1)),
              correctionReason: 'التوثيق موجود في ملف منفصل'));
      final versions = corrected['evaluations'] as List;
      expect(versions.map((e) => e['version']), [1, 2]);
      expect(versions.first['total'], 8);
      expect(versions.last['total'], 10);
      expect(LabRubric.explainForStudent(corrected),
          contains('سبب التصحيح: التوثيق موجود في ملف منفصل'));
      expect(LabSubmissions.verify(corrected), isTrue);
    });
  });

  group(
      'section_05_item_08 سجل المحاولات: وقت وبيئة ومدخلات ونتيجة وأخطاء وإعادة',
      () {
    Map<String, dynamic> attempt(String id, String outcome,
            {int minute = 0, String? retryOf, String error = ''}) =>
        {
          'id': id,
          'labId': 'lab1',
          'stepId': 's1',
          'outcome': outcome,
          'at': at.add(Duration(minutes: minute)).toIso8601String(),
          'environment': 'Android 15',
          'input': '10.0.0.1/8',
          'observation': 'الناتج',
          if (error.isNotEmpty) 'error': error,
          if (retryOf != null) 'retryOf': retryOf,
        };

    test('duplicates are refused and a retry must point at a failure', () {
      final log = LabWorkflow.recordAttempt(
          const [], attempt('a1', 'failed', error: 'قناع خاطئ'));
      expect(
          () => LabWorkflow.recordAttempt(
              log, {...attempt('a2', 'failed', error: 'قناع خاطئ')}),
          throwsFormatException,
          reason: 'same lab, step, outcome, time and observation');
      final ok = LabWorkflow.recordAttempt(
          log, attempt('a2', 'passed', minute: 5, retryOf: 'a1'));
      expect(LabWorkflow.openFailures(ok), isEmpty);
      expect(
          () => LabWorkflow.recordAttempt(
              ok, attempt('a3', 'passed', minute: 9, retryOf: 'a2')),
          throwsFormatException);
      expect(ok.first['environment'], 'Android 15');
      expect(ok.first['error'], 'قناع خاطئ');
    });

    test('failures are never dropped when the log is full', () {
      var log = <Map<String, dynamic>>[
        for (var i = 0; i < LabWorkflow.attemptLimit; i++)
          attempt('f$i', 'failed', minute: i, error: 'e')
      ];
      expect(
          () => LabWorkflow.recordAttempt(
              log, attempt('new', 'passed', minute: 9999)),
          throwsFormatException);
      log = [
        attempt('p0', 'passed', minute: -1),
        ...log.skip(1),
      ];
      final next = LabWorkflow.recordAttempt(
          log, attempt('new', 'passed', minute: 9999));
      expect(next.length, LabWorkflow.attemptLimit);
      expect(next.any((r) => r['id'] == 'p0'), isFalse);
      expect(next.where((r) => r['outcome'] == 'failed').length,
          LabWorkflow.attemptLimit - 1);
    });

    test('the CSV export keeps every column and neutralises formulas', () {
      final log = LabWorkflow.recordAttempt(const [], {
        ...attempt('a1', 'failed'),
        'error': '=HYPERLINK("x")',
      });
      final csv = LabWorkflow.exportCsv(log);
      expect(csv.startsWith('\uFEFF'), isTrue);
      expect(csv, contains(LabWorkflow.csvColumns.join(',')));
      expect(csv, contains('"\'=HYPERLINK(""x"")"'));
      expect(csv, contains('Android 15'));
    });
  });

  group('section_05_item_05 الواجهة: خطة مرتبطة بالمنهج وتنفيذ مسجل', () {
    late Directory dir;
    WidgetHive.register();
    setUp(() => dir = WidgetHive.tempDir('labs_acceptance_'));

    Future<LocalStore> openStore(WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 3000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      return (await tester.runAsync(() async {
        Hive.init(dir.path);
        final box = await Hive.openBox<String>(
            'labs_acc_${DateTime.now().microsecondsSinceEpoch}');
        return LocalStore.fromBox(box);
      }))!;
    }

    testWidgets('without lessons and skills no plan can be created',
        (tester) async {
      final store = await openStore(tester);
      await tester.pumpWidget(
          MaterialApp(home: LabWorkspaceScreen(store: store, initialTab: 2)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('خطة تدريب جديدة'));
      await tester.pumpAndSettle();
      expect(find.textContaining('أنشئ درسًا ومهارة في المنهج أولًا'),
          findsOneWidget);
      expect(store.readRecords(LabPlans.key), isEmpty);
    });

    testWidgets(
        'a plan created on screen is tied to a lesson and skill, and its execution is logged with them',
        (tester) async {
      final store = await openStore(tester);
      await tester
          .runAsync(() => store.writeRecords(AcademyCurriculum.nodesKey, [
                {
                  'id': 'les1',
                  'type': 'lesson',
                  'title': 'درس العنونة',
                  'status': 'published',
                  'archived': false
                },
                {
                  'id': 'sk1',
                  'type': 'skill',
                  'title': 'مهارة تقسيم الشبكات',
                  'status': 'published',
                  'archived': false
                },
              ]));
      await tester.pumpWidget(
          MaterialApp(home: LabWorkspaceScreen(store: store, initialTab: 2)));
      await tester.pumpAndSettle();

      await tester.tap(find.text('خطة تدريب جديدة'));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.widgetWithText(TextField, 'عنوان الخطة *'), 'خطة العنونة');
      await tester.enterText(find.widgetWithText(TextField, 'الخطوات *'),
          'احسب القناع | 10.0.0.0/8 | 255.0.0.0 | القناع صحيح');
      await tester.tap(find.text('حفظ الخطة'));
      await settleStorage(tester);

      final saved = store.readRecords(LabPlans.key).single;
      expect(saved['lessonId'], 'les1');
      expect(saved['skillId'], 'sk1');
      expect(find.textContaining('الدرس: درس العنونة'), findsOneWidget);

      await tester.tap(find.byTooltip('تسجيل تنفيذ').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('يُسجل التنفيذ على الدرس «درس العنونة»'),
          findsOneWidget);
      await tester.tap(find.text('تسجيل التنفيذ'));
      await tester.pumpAndSettle();
      expect(find.text('اكتب ما شاهدته عند نجاح الخطوة'), findsOneWidget,
          reason: 'the refusal reason is shown, nothing is saved');
      expect(store.readRecords(LabWorkflow.attemptsKey), isEmpty);
      await tester.enterText(
          find.widgetWithText(TextField, 'ما شاهدته'), 'ظهر 255.0.0.0');
      await tester.tap(find.text('تسجيل التنفيذ'));
      await settleStorage(tester);

      final logged = store.readRecords(LabWorkflow.attemptsKey).single;
      expect(logged['planId'], saved['id']);
      expect(logged['lessonId'], 'les1');
      expect(logged['skillId'], 'sk1');
      expect(logged['input'], '10.0.0.0/8');
      expect(logged['observation'], 'ظهر 255.0.0.0');
      expect(find.text('نجحت كل الخطوات.'), findsOneWidget);
    });

    testWidgets(
        'section_05_item_04 + _06: a challenge written on screen takes a fingerprinted submission and refuses a second one while pending',
        (tester) async {
      final store = await openStore(tester);
      await tester.pumpWidget(
          MaterialApp(home: LabWorkspaceScreen(store: store, initialTab: 3)));
      await tester.pumpAndSettle();

      await tester.tap(find.text('تحدٍّ جديد'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حفظ التحدي'));
      await tester.pumpAndSettle();
      expect(find.text('عنوان التحدي فارغ'), findsOneWidget,
          reason: 'the refusal reason is shown in the dialog');
      await tester.enterText(
          find.widgetWithText(TextField, 'عنوان التحدي *'), 'قسّم الشبكة');
      await tester.enterText(find.widgetWithText(TextField, 'السيناريو *'),
          'لديك شبكة /24 تحتاج أربع شبكات فرعية.');
      await tester.enterText(
          find.widgetWithText(TextField, 'اختبارات القبول *'),
          'أربع شبكات\nلا تداخل');
      await tester.enterText(find.widgetWithText(TextField, 'معايير التقييم'),
          'صحة التقسيم | 6\nالتوثيق | 4');
      await tester.tap(find.text('حفظ التحدي'));
      await settleStorage(tester);

      final challenge = store.readRecords(LabChallengeStore.key).single;
      expect((challenge['rubric'] as List).map((r) => r['points']), [6, 4]);
      expect(find.text('معايير التقييم: صحة التقسيم (6)، التوثيق (4)'),
          findsOneWidget);

      await tester.enterText(
          find.widgetWithText(TextField, 'حلك'), '192.168.1.0/26 ...');
      await tester.tap(find.text('إرسال الحل للمراجعة'));
      await settleStorage(tester);
      final sub = store.readRecords(LabWorkflow.submissionsKey).single;
      expect(sub['challengeId'], challenge['id']);
      expect(sub['version'], 1);
      expect(LabSubmissions.verify(sub), isTrue);
      expect(find.textContaining('البصمة سليمة'), findsOneWidget);

      await tester.enterText(
          find.widgetWithText(TextField, 'حلك'), 'محاولة ثانية');
      await tester.tap(find.text('إرسال الحل للمراجعة'));
      await settleStorage(tester);
      expect(find.textContaining('بانتظار المراجعة؛ لا يُرسل حل آخر'),
          findsWidgets);
      expect(store.readRecords(LabWorkflow.submissionsKey), hasLength(1));
    });

    testWidgets(
        'section_05_item_07: rubric grading on screen needs a named reviewer and a reason for each lost point; a correction keeps the first evaluation',
        (tester) async {
      final store = await openStore(tester);
      const challenge = LabChallenge(
          id: 'ch1',
          title: 'قسّم الشبكة',
          scenario: 's',
          level: 'beginner',
          hints: [],
          timeLimitMinutes: 10,
          acceptanceTests: ['أ'],
          rubric: [
            {'id': 'c1', 'title': 'صحة التقسيم', 'points': 6},
            {'id': 'c2', 'title': 'التوثيق', 'points': 4},
          ],
          sample: false);
      await tester.runAsync(() async {
        await store.writeRecords(LabChallengeStore.key,
            [LabChallengeStore.toRow(challenge, now: at)]);
        await store.writeRecords(LabWorkflow.submissionsKey, [
          LabSubmissions.create(
              id: 'sub1',
              challengeId: 'ch1',
              text: 'حل الطالب',
              at: at,
              existing: const [])
        ]);
      });
      await tester.pumpWidget(
          MaterialApp(home: LabWorkspaceScreen(store: store, initialTab: 4)));
      await tester.pumpAndSettle();

      await tester.tap(find.text('تقييم بالمعايير'));
      await tester.pumpAndSettle();
      expect(find.text('اكتب اسم المقيّم أولًا.'), findsOneWidget);

      await tester.enterText(
          find.widgetWithText(TextField, 'معرّف المراجع (المعلم)'), 'teacher1');
      await tester.tap(find.text('تقييم بالمعايير'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<int>).at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('حفظ التقييم'));
      await tester.pumpAndSettle();
      expect(find.text('اذكر سبب نقص الدرجة في: التوثيق'), findsOneWidget);
      await tester.enterText(
          find.widgetWithText(TextField, 'سبب نقص الدرجة *'), 'التوثيق ناقص');
      await tester.tap(find.text('حفظ التقييم'));
      await tester.pumpAndSettle();
      expect(find.text('اكتب خطوة تحسين واحدة على الأقل'), findsOneWidget);
      await tester.enterText(
          find.widgetWithText(TextField, 'خطوات التحسين (سطر لكل خطوة)'),
          'وثّق الدوال');
      await tester.tap(find.text('حفظ التقييم'));
      await settleStorage(tester);

      var saved = store.readRecords(LabWorkflow.submissionsKey).single;
      expect(saved['state'], 'approved');
      expect((saved['evaluations'] as List).single['total'], 8);
      expect((saved['evaluations'] as List).single['reviewerId'], 'teacher1');

      await tester.tap(find.text('الحلول المقيّمة (1)'));
      await tester.pumpAndSettle();
      expect(
          find.textContaining('التوثيق: 2/4 — التوثيق ناقص'), findsOneWidget);
      await tester.tap(find.byTooltip('تصحيح التقييم'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حفظ التقييم'));
      await tester.pumpAndSettle();
      expect(find.text('اكتب سبب التصحيح'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'سبب التصحيح *'),
          'التوثيق في ملف منفصل');
      await tester.tap(find.text('حفظ التقييم'));
      await settleStorage(tester);

      saved = store.readRecords(LabWorkflow.submissionsKey).single;
      final versions = saved['evaluations'] as List;
      expect(versions.map((e) => e['version']), [1, 2]);
      expect(versions.first['total'], 8);
      expect(versions.last['total'], 10);
      expect(versions.last['correctionReason'], 'التوثيق في ملف منفصل');
      expect(LabSubmissions.verify(saved), isTrue);
    });
  });
}
