import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/community/community_hub_screen.dart';
import 'package:smart_horizons_academy/features/community/private_messages_screen.dart';

import 'support/widget_hive.dart';

/// A fake academyPrivateMessages with the server's rules that matter to the
/// UI: student-to-student refused, reports for admins only.
class FakeMessages {
  FakeMessages({this.role = 'student'});
  String role;
  final calls = <Map<String, dynamic>>[];
  final thread = <Map<String, dynamic>>[];
  final reports = <Map<String, dynamic>>[];

  Future<Map<String, dynamic>> call(Map<String, dynamic> data) async {
    calls.add(data);
    switch (data['action']) {
      case 'inbox':
        return {
          'items': thread.isEmpty
              ? <Object>[]
              : [
                  {
                    'conversationId': 'pm_1',
                    'otherUid': 'teacher1',
                    'otherLabel': 'teacher1@school.org',
                    'lastText': thread.last['text'],
                    'lastFromSelf': thread.last['fromUid'] == 'student1',
                    'lastAtMs': 1,
                    'unread': 1,
                  }
                ]
        };
      case 'send':
        if (data['toEmail'] == 'student2@school.org') {
          throw Exception('message_students_not_allowed');
        }
        thread.add({
          'seq': thread.length + 1,
          'fromUid': 'student1',
          'text': data['text'],
          'createdAtMs': 2
        });
        thread.add({
          'seq': thread.length + 1,
          'fromUid': 'teacher1',
          'text': 'رد المعلم',
          'createdAtMs': 3
        });
        return {'conversationId': 'pm_1', 'seq': thread.length};
      case 'read':
        return {'items': thread};
      case 'report':
        reports.add(data);
        return {'reported': true};
      case 'reports':
        if (role != 'admin') throw Exception('permission_denied');
        return {'items': <Object>[]};
    }
    throw UnimplementedError('${data['action']}');
  }
}

void main() {
  WidgetHive.register();

  Future<void> pump(WidgetTester tester, Widget home) async {
    await tester.binding.setSurfaceSize(const Size(900, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: home));
    await tester.pumpAndSettle();
  }

  testWidgets('compose, read the reply and report it', (tester) async {
    final server = FakeMessages();
    await pump(tester,
        PrivateMessagesScreen(institutionId: 'school1', caller: server.call));
    expect(find.text('لا توجد محادثات بعد'), findsOneWidget);

    await tester.tap(find.text('رسالة جديدة'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'بريد المعلم أو المسؤول في مؤسستك'),
        'teacher1@school.org');
    await tester.enterText(
        find.widgetWithText(TextField, 'الرسالة'), 'سؤال عن الواجب');
    await tester.tap(find.text('إرسال'));
    await tester.pumpAndSettle();
    // Opens the conversation after sending.
    expect(find.text('سؤال عن الواجب'), findsOneWidget);
    expect(find.text('رد المعلم'), findsOneWidget);
    expect(
        server.calls.firstWhere((c) => c['action'] == 'send')['institutionId'],
        'school1');

    await tester.longPress(find.text('رد المعلم'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'السبب'), 'محتوى غير مناسب في الرد');
    await tester.tap(find.text('إرسال'));
    await tester.pumpAndSettle();
    expect(server.reports.single['seq'], 2);
    expect(find.text('وصل البلاغ إلى مسؤول المؤسسة للمراجعة.'), findsOneWidget);
  });

  testWidgets('student-to-student is explained, not sent', (tester) async {
    final server = FakeMessages();
    await pump(tester,
        PrivateMessagesScreen(institutionId: 'school1', caller: server.call));
    await tester.tap(find.text('رسالة جديدة'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'بريد المعلم أو المسؤول في مؤسستك'),
        'student2@school.org');
    await tester.enterText(find.widgetWithText(TextField, 'الرسالة'), 'مرحبا');
    await tester.tap(find.text('إرسال'));
    await tester.pumpAndSettle();
    expect(find.textContaining('بين الطلاب غير متاحة'), findsOneWidget);
  });

  testWidgets('the reports queue refuses non-admins with a message',
      (tester) async {
    final server = FakeMessages();
    await pump(tester,
        PrivateMessagesScreen(institutionId: 'school1', caller: server.call));
    await tester.tap(find.byTooltip('بلاغات الرسائل (للمسؤول)'));
    await tester.pumpAndSettle();
    expect(find.text('هذه العملية غير متاحة لحسابك.'), findsOneWidget);
  });

  Future<LocalStore> store(WidgetTester tester, String box) async {
    final dir = WidgetHive.tempDir('community_');
    return (await tester.runAsync(() async {
      Hive.init(dir.path);
      return LocalStore.fromBox(await Hive.openBox<String>(box));
    }))!;
  }

  testWidgets('hub: forums lead to the lesson discussion path', (tester) async {
    await pump(
        tester,
        CommunityHubScreen(
            store: await store(tester, 'hub_forums'),
            focus: CommunityFocus.forums));
    expect(find.text('اختر برنامجك ثم الدرس'), findsOneWidget);
    expect(find.textContaining('نقاشات الدرس بإشراف المعلم'), findsOneWidget);
  });

  testWidgets('hub: messages open the messages screen when available',
      (tester) async {
    final server = FakeMessages();
    await pump(
        tester,
        CommunityHubScreen(
            store: await store(tester, 'hub_messages'),
            focus: CommunityFocus.messages,
            messagesBuilder: (_) => PrivateMessagesScreen(
                institutionId: 'school1', caller: server.call)));
    await tester.tap(find.text('فتح الرسائل'));
    await tester.pumpAndSettle();
    expect(find.byType(PrivateMessagesScreen), findsOneWidget);
  });

  testWidgets('hub: questions say there is no accepted-answer marking yet',
      (tester) async {
    await pump(
        tester,
        CommunityHubScreen(
            store: await store(tester, 'hub_qa'),
            focus: CommunityFocus.questions));
    expect(find.textContaining('لا يوجد بعد تمييز «إجابة معتمدة»'),
        findsOneWidget);
  });
}
