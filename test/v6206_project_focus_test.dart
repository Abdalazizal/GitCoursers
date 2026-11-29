import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/projects/project_tracker.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/projects/project_tracker_screen.dart';

import 'support/widget_hive.dart';

/// Projects menu entries (teams, submissions, peer and supervisor review,
/// showcase) open the real project board, not the generic records template.
void main() {
  WidgetHive.register();
  final now = DateTime.utc(2026, 11, 14, 9);
  Map<String, dynamic> project(String id, String title,
          {String? workflow, bool showcase = false}) =>
      {
        ...ProjectTracker.createProject(id: id, title: title, now: now),
        if (workflow != null) 'workflow': workflow,
        if (showcase) ...{'showcase': true, 'showcaseConsent': true},
      };

  Future<void> open(WidgetTester tester, String box, ProjectFocus focus) async {
    await tester.binding.setSurfaceSize(const Size(1100, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final dir = WidgetHive.tempDir('project_focus_');
    final store = (await tester.runAsync(() async {
      Hive.init(dir.path);
      final s = LocalStore.fromBox(await Hive.openBox<String>(box));
      await s.writeRecords(ProjectTracker.projectsKey, [
        project('p1', 'مشروع منشور', workflow: 'completed', showcase: true),
        project('p2', 'مشروع مكتمل غير منشور', workflow: 'completed'),
        // The workflow rules make a published project completed + consented;
        // an active one never shows in the gallery.
        project('p3', 'مشروع قيد العمل', workflow: 'in_progress'),
      ]);
      return s;
    }))!;
    await tester.pumpWidget(
        MaterialApp(home: ProjectTrackerScreen(store: store, focus: focus)));
    await tester.pumpAndSettle();
  }

  testWidgets('showcase lists only completed, published projects',
      (tester) async {
    await open(tester, 'pf_show', ProjectFocus.showcase);
    expect(find.text('معرض الأعمال'), findsWidgets);
    expect(find.text('مشروع منشور'), findsOneWidget);
    expect(find.text('مشروع مكتمل غير منشور'), findsNothing);
    expect(find.text('مشروع قيد العمل'), findsNothing);
    // Switching to the projects view shows them all.
    await tester.tap(find.widgetWithText(ChoiceChip, 'المشاريع'));
    await tester.pumpAndSettle();
    expect(find.text('مشروع مكتمل غير منشور'), findsOneWidget);
  });

  testWidgets('focus entries explain where the action lives', (tester) async {
    await open(tester, 'pf_team', ProjectFocus.team);
    expect(find.textContaining('زر «أعضاء الفريق»'), findsOneWidget);
    expect(find.text('مشروع مكتمل غير منشور'), findsOneWidget,
        reason: 'opens the projects list');
  });
}
