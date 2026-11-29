import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/administration/foundation_platform_panels.dart';

/// A fake root console server that keeps the same rules as the real one:
/// the requester cannot approve, only the approver may execute.
class FakeRootServer {
  FakeRootServer(this.actor);
  String actor;
  final calls = <String>[];
  final approvals = <Map<String, dynamic>>[];
  final settings = <String, Object>{'registrationEnabled': true};

  Future<Map<String, dynamic>> call(String name,
      [Map<String, dynamic> data = const {}]) async {
    calls.add(name);
    switch (name) {
      case 'foundationListAdminApprovals':
        return {
          'approvals': [
            for (final a in approvals)
              {
                ...a,
                'canApprove':
                    a['status'] == 'pending' && a['requestedBy'] != actor,
                'canExecute':
                    a['status'] == 'approved' && a['approvedBy'] == actor,
              }
          ]
        };
      case 'foundationRequestAdminApproval':
        final ticket = 'SHCA-${'a' * 31}${approvals.length}';
        approvals.add({
          'ticket': ticket,
          'targetUid': data['uid'],
          'role': 'admin',
          'status': 'pending',
          'reason': data['reason'],
          'requestedBy': actor,
          'createdAtMs': 1,
          'expiresAtMs': 2,
        });
        return {'ticket': ticket};
      case 'foundationApproveAdminRole':
        final a = approvals.firstWhere((x) => x['ticket'] == data['ticket']);
        if (a['requestedBy'] == actor) {
          throw Exception('admin_independent_approval_required');
        }
        a['status'] = 'approved';
        a['approvedBy'] = actor;
        return {'approved': true};
      case 'foundationGetSettings':
        return {'settings': Map<String, dynamic>.from(settings)};
      case 'foundationSetSetting':
        settings[data['key'] as String] = data['value'] as Object;
        return {'updated': true};
    }
    throw UnimplementedError(name);
  }
}

void main() {
  Future<void> pump(WidgetTester tester, Widget child) async {
    await tester.binding.setSurfaceSize(const Size(900, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child))));
    await tester.pumpAndSettle();
  }

  testWidgets('request, independent approval, then execute by the approver',
      (tester) async {
    final server = FakeRootServer('root1');
    String? executed;
    Widget panel() => AdminApprovalsPanel(
        key: UniqueKey(),
        call: server.call,
        selectedUid: 'u9',
        selectedEmail: 'u9@example.org',
        onExecuteTicket: (ticket, uid) => executed = '$uid:$ticket');
    await pump(tester, panel());

    // Short reasons are refused before reaching the server.
    await tester.enterText(find.byType(TextField), 'قصير');
    await tester.tap(find.text('طلب الاعتماد'));
    await tester.pumpAndSettle();
    expect(find.text('اكتب سببًا من 12 إلى 500 حرف.'), findsOneWidget);
    expect(server.calls, isNot(contains('foundationRequestAdminApproval')));

    await tester.enterText(
        find.byType(TextField), 'ترقية رئيس قسم التدريب إلى مدير');
    await tester.tap(find.text('طلب الاعتماد'));
    await tester.pumpAndSettle();
    expect(find.textContaining('SHCA-'), findsWidgets);
    // The requester sees the request but cannot approve it.
    expect(find.text('اعتماد'), findsNothing);

    // A second root approves, then may execute.
    server.actor = 'root2';
    await pump(tester, panel());
    await tester.tap(find.text('اعتماد'));
    await tester.pumpAndSettle();
    expect(find.text('تنفيذ الترقية'), findsOneWidget);
    await tester.tap(find.text('تنفيذ الترقية'));
    expect(executed, startsWith('u9:SHCA-'));
  });

  testWidgets('settings load, toggle and validate before saving',
      (tester) async {
    final server = FakeRootServer('root1');
    await pump(tester, PlatformSettingsPanel(call: server.call));
    expect(
        tester
            .widget<SwitchListTile>(
                find.widgetWithText(SwitchListTile, 'إتاحة التسجيل'))
            .value,
        isTrue);

    await tester.tap(find.widgetWithText(SwitchListTile, 'وضع الصيانة'));
    await tester.pumpAndSettle();
    expect(server.settings['maintenanceMode'], true);
    expect(find.text('حُفظ الإعداد وسُجّل في التدقيق.'), findsOneWidget);

    await tester.enterText(
        find.widgetWithText(TextField, 'بريد الدعم'), 'ليس-بريدًا');
    await tester.tap(find.text('حفظ').first);
    await tester.pumpAndSettle();
    expect(find.text('بريد غير صالح'), findsOneWidget);
    expect(server.settings.containsKey('supportEmail'), isFalse);

    await tester.enterText(find.widgetWithText(TextField, 'بريد الدعم'),
        'support@academy.example');
    await tester.tap(find.text('حفظ').first);
    await tester.pumpAndSettle();
    expect(server.settings['supportEmail'], 'support@academy.example');
  });

  test('client validation mirrors the server limits', () {
    expect(PlatformSettingsPanel.new, isNotNull);
    expect(PlatformSettingsPanelValidation.check('supportEmail', 'a@b.co'),
        isNull);
    expect(
        PlatformSettingsPanelValidation.check(
            'privacyPolicyVersion', 'x' * 161),
        'الحد 160 حرفًا');
  });
}
