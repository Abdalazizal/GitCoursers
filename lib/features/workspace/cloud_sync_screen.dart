import '../../app/widgets/academy_app_bar.dart';
import '../../core/cloud/workspace_field_merge.dart';
import '../../app/widgets/academy_select_field.dart';
import '../../core/home/home_event_log.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/home/home_goals.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/home/home_resume.dart';
import '../../core/home/home_journey.dart';
import '../../core/home/home_focus.dart';
import '../../core/home/home_alerts.dart';
import '../../core/home/home_theme_backup.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import '../../core/cloud/cloud_backup_service.dart';
import '../../core/cloud/sync_merge.dart';
import '../../core/cloud/sync_audit.dart';
import '../../core/cloud/conflict_resolution.dart';
import '../../core/storage/backup_codec.dart';
import '../../core/storage/local_store.dart';
import '../../core/learning/study_plan.dart';
import '../../core/home/home_hub.dart';
import '../../core/catalog/section_repository.dart';
import '../../core/catalog/catalog_preferences.dart';

import '../../core/errors/academy_error_text.dart';

class CloudSyncScreen extends StatefulWidget {
  const CloudSyncScreen({super.key, required this.store, required this.keys});
  final LocalStore store;
  final List<String> keys;
  @override
  State<CloudSyncScreen> createState() => _CloudSyncScreenState();
}

class _CloudSyncScreenState extends State<CloudSyncScreen> {
  bool busy = false;
  String status = 'المزامنة اختيارية ولا تُرفع بياناتك تلقائياً.';
  // Lazy: CloudBackupService reads FirebaseAuth/FirebaseFirestore instances,
  // which throw when the cloud is not configured. Created eagerly, the whole
  // screen failed to build (a grey error box) in local mode.
  late final service = CloudBackupService();

  /// False when Firebase is not initialised (local mode or missing config).
  bool get cloudReady => Firebase.apps.isNotEmpty;
  late final String? openedAccount;

  @override
  void initState() {
    super.initState();
    openedAccount = widget.store.activeAccount;
  }

  Map<String, List<Map<String, dynamic>>> readLocal() {
    final raw = <String, List<Map<String, dynamic>>>{
      for (final key in widget.keys) key: widget.store.readRecords(key),
    };
    // Normalizes legacy singleton settings that historically had no 'id'.
    // ID-based cloud conflict resolution otherwise crashes on those records.
    return WorkspaceBackupCodec.decode(
        WorkspaceBackupCodec.encode(raw), widget.keys);
  }

  Future<void> upload() async {
    await run(() async {
      final uid = service.verifiedUser.uid;
      if (openedAccount != uid || widget.store.activeAccount != uid) {
        throw StateError('تغير الحساب');
      }
      final baseline = await service.download(uid: uid);
      if (!mounted) return 'أُلغي الرفع';
      service.assertAccount(uid);
      final rawBefore = {
        for (final key in widget.keys) key: widget.store.read(key)
      };
      final local = readLocal();
      final payload = WorkspaceBackupCodec.encode(local);
      final confirmed = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('رفع نسخة إلى حسابك؟'),
                  content: Text(
                      '${baseline == null ? 'لا توجد نسخة سابقة.' : 'توجد نسخة سحابية ستُستبدل بعد التأكيد.'}\nالأقسام: ${local.length}. قد تحتوي البيانات على ملاحظات شخصية.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('رفع النسخة'))
                  ]));
      if (confirmed != true || !mounted) return 'أُلغي الرفع';
      service.assertAccount(uid);
      if (widget.store.activeAccount != uid ||
          rawBefore.entries.any((e) => widget.store.read(e.key) != e.value)) {
        throw StateError('تغيرت البيانات؛ أعد المعاينة');
      }
      await service.upload(payload, uid: uid, expectedPayload: baseline);
      return 'تم رفع نسخة من ${local.length} قسماً إلى حسابك.';
    });
  }

  Future<WorkspaceConflictChoices?> resolveConflicts(
      Map<String, SyncSectionAudit> audit,
      Map<String, List<Map<String, dynamic>>> local,
      Map<String, List<Map<String, dynamic>>> remote) async {
    final decisions = <String, String>{};
    final fieldChoices = <String, Set<String>>{};
    final entries = <(String, String)>[];
    for (final entry in audit.entries) {
      for (final id in entry.value.conflicts) {
        entries.add((entry.key, id));
      }
    }
    if (entries.isEmpty) {
      return WorkspaceConflictChoices(decisions, fieldChoices);
    }
    return horizonShowDialog<WorkspaceConflictChoices>(
      context: context,
      builder: (ctx) => StatefulBuilder(
          builder: (ctx, update) => AlertDialog(
                title: Text('مراجعة ${entries.length} تعارض'),
                content: SizedBox(
                  width: 560,
                  height: 420,
                  child: HorizonListView.builder(
                    itemCount: entries.length,
                    itemBuilder: (ctx, index) {
                      final (section, id) = entries[index];
                      final key = WorkspaceFieldMerge.key(section, id);
                      final localRow =
                          local[section]!.firstWhere((row) => row['id'] == id);
                      final remoteRow =
                          remote[section]!.firstWhere((row) => row['id'] == id);
                      final fields = WorkspaceFieldMerge.differences(
                          section, localRow, remoteRow);
                      return HorizonPanel(
                          padding: EdgeInsets.zero,
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('$section — $id',
                                      style:
                                          Theme.of(ctx).textTheme.titleSmall),
                                  Text('المحلي: $localRow',
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis),
                                  Text('السحابي: $remoteRow',
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis),
                                  AcademySelectField<String>(
                                      label: 'قرار حل التعارض',
                                      icon: Icons.compare_arrows_rounded,
                                      value: decisions[key] ?? 'local',
                                      options: {
                                        'local': 'الاحتفاظ بالمحلي',
                                        'cloud': 'اختيار السحابي',
                                        if (fields.isNotEmpty)
                                          'fields': 'اختيار الحقول يدويًا'
                                      },
                                      onChanged: (value) {
                                        if (value != null) {
                                          update(() => decisions[key] = value);
                                        }
                                      }),
                                  if (decisions[key] == 'fields') ...[
                                    const Text(
                                        'تظل بقية الحقول من السجل المحلي. اختر الحقول المراد نقلها من السحابة.'),
                                    for (final field in fields)
                                      CheckboxListTile(
                                          value: fieldChoices[key]
                                                  ?.contains(field) ??
                                              false,
                                          controlAffinity:
                                              ListTileControlAffinity.leading,
                                          title: Text(field),
                                          subtitle: Text(
                                              'المحلي: ${localRow[field]}\nالسحابي: ${remoteRow[field]}',
                                              maxLines: 6,
                                              overflow: TextOverflow.ellipsis),
                                          onChanged: (checked) => update(() {
                                                final picked =
                                                    fieldChoices.putIfAbsent(
                                                        key, () => <String>{});
                                                if (checked == true) {
                                                  picked.add(field);
                                                } else {
                                                  picked.remove(field);
                                                }
                                              })),
                                  ],
                                ]),
                          ));
                    },
                  ),
                ),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx,
                          WorkspaceConflictChoices(decisions, fieldChoices)),
                      child: const Text('اعتماد الاختيارات')),
                ],
              )),
    );
  }

  Future<void> download() async {
    await run(() async {
      final uid = service.verifiedUser.uid;
      if (openedAccount != uid || widget.store.activeAccount != uid) {
        throw StateError('تغير الحساب');
      }
      final payload = await service.download(uid: uid);
      if (openedAccount != uid || widget.store.activeAccount != uid) {
        throw StateError('تغير الحساب');
      }
      if (payload == null) return 'لا توجد نسخة سحابية لهذا الحساب.';
      final remote = WorkspaceBackupCodec.decode(payload, widget.keys);
      final rawBefore = <String, String?>{
        for (final key in widget.keys) key: widget.store.read(key)
      };
      final local = readLocal();
      final audit = SyncAudit.inspect(local, remote);
      final conflicts =
          audit.values.fold<int>(0, (sum, item) => sum + item.conflictCount);
      final localOnly =
          audit.values.fold<int>(0, (sum, item) => sum + item.localOnly);
      final remoteOnly =
          audit.values.fold<int>(0, (sum, item) => sum + item.remoteOnly);
      if (!mounted) return 'تم إلغاء العملية.';
      final choice = await horizonShowDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('مراجعة النسخة قبل الاستعادة'),
                  content: Text(
                      'الأقسام السحابية: ${remote.length}\nالسجلات السحابية: ${remote.values.fold<int>(0, (s, v) => s + v.length)}\nالسجلات المحلية: ${local.values.fold<int>(0, (s, v) => s + v.length)}\nمحلية فقط: $localOnly | سحابية فقط: $remoteOnly\nسجلات متعارضة: $conflicts\n\nالدمج يحافظ على السجلات المحلية عند تطابق المعرّف. الاستبدال يحذف بيانات الأقسام الموجودة في النسخة السحابية فقط.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, 'replace'),
                        child: const Text('استبدال الأقسام السحابية')),
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, 'cloud'),
                        child: const Text('دمج مع أولوية السحابة')),
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, 'individual'),
                        child: const Text('اختيار لكل سجل')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, 'merge'),
                        child: const Text('دمج آمن'))
                  ]));
      if (choice == null) return 'لم تُجرَ تغييرات.';
      final decisions = choice == 'individual'
          ? await resolveConflicts(audit, local, remote)
          : const WorkspaceConflictChoices({}, {});
      if (decisions == null) return 'أُلغيت مراجعة التعارضات.';
      final replacement = choice == 'individual'
          ? ConflictResolution.applyChoices(local, remote, decisions)
          : choice == 'merge'
              ? SyncMerge.mergeAll(local, remote)
              : choice == 'cloud'
                  ? SyncMerge.mergeAll(local, remote, cloudWins: true)
                  : {...local, ...remote};
      // Validate merged data using the same portable-backup schema.
      final validated = WorkspaceBackupCodec.decode(
          WorkspaceBackupCodec.encode(replacement), widget.keys);
      if (validated.containsKey(StudyPlan.key)) {
        final issues = StudyPlan.validate(validated[StudyPlan.key]!);
        if (issues.isNotEmpty) throw FormatException(issues.first);
      }
      if (validated.containsKey(CatalogPreferences.key) &&
          CatalogPreferences.validate(validated[CatalogPreferences.key]!)
              .isNotEmpty) {
        throw const FormatException('مفضلات التنقل غير صالحة');
      }
      if (validated.containsKey(SectionRepository.key)) {
        final issues =
            SectionRepository.check(validated[SectionRepository.key]!);
        if (issues.isNotEmpty) throw FormatException(issues.first);
      }
      if (validated.containsKey(HomeHub.settingsKey)) {
        final prefs = validated[HomeHub.settingsKey]!;
        if (prefs.length > 1 ||
            prefs.any((r) => r['id'] != 'home_preferences')) {
          throw const FormatException('تفضيلات الرئيسية غير صالحة');
        }
      }
      if (validated.containsKey(HomeFocus.historyKey) &&
          HomeFocus.validateHistory(validated[HomeFocus.historyKey]!)
              .isNotEmpty) {
        throw const FormatException('سجلات التركيز غير صالحة');
      }
      if (validated.containsKey(HomeFocus.activeKey) &&
          HomeFocus.validateActive(validated[HomeFocus.activeKey]!)
              .isNotEmpty) {
        throw const FormatException('جلسة التركيز غير صالحة');
      }
      if (validated.containsKey(HomeAlerts.key) &&
          HomeAlerts.validateSnoozes(validated[HomeAlerts.key]!).isNotEmpty) {
        throw const FormatException('تأجيل التذكيرات غير صالح');
      }
      if (validated.containsKey(HomeThemeBackup.key) &&
          HomeThemeBackup.validate(validated[HomeThemeBackup.key]!)
              .isNotEmpty) {
        throw const FormatException('بيانات المظهر غير صالحة');
      }
      if (validated.containsKey(HomeGoals.key) &&
          HomeGoals.validate(validated[HomeGoals.key]!).isNotEmpty) {
        throw const FormatException('الأهداف التعليمية غير صالحة');
      }
      if (validated.containsKey(HomeResume.key) &&
          HomeResume.validate(validated[HomeResume.key]!).isNotEmpty) {
        throw const FormatException('نقاط المتابعة غير صالحة');
      }
      if (validated.containsKey(HomeJourney.key) &&
          HomeJourney.validate(validated[HomeJourney.key]!).isNotEmpty) {
        throw const FormatException('الرحلات الدراسية غير صالحة');
      }
      if (validated.containsKey(HomeEventLog.key) &&
          HomeEventLog.validate(validated[HomeEventLog.key]!).isNotEmpty) {
        throw const FormatException('سجل عمليات الرئيسية غير صالح');
      }
      if (!mounted) return 'ألغيت العملية.';
      service.assertAccount(uid);
      if (await service.download(uid: uid) != payload) {
        throw StateError('تغيرت النسخة السحابية؛ أعد المعاينة');
      }
      if (!mounted || widget.store.activeAccount != uid) return 'تغيرت الجلسة.';
      await widget.store.writeRecordsBatch(validated,
          expectedRaw: rawBefore, guardAccount: true, expectedAccount: uid);
      if (mounted) {
        Navigator.pop(context, true); // Workspace reloads after return.
      }
      return 'تمت الاستعادة بنجاح.';
    });
  }

  Future<void> run(Future<String> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      status = 'جارٍ التنفيذ…';
    });
    try {
      final result = await action();
      if (mounted) setState(() => status = result);
    } catch (e) {
      if (mounted) {
        setState(() => status = 'تعذرت العملية: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AcademyAppBar(title: const Text('مركز النسخ السحابي الآمن')),
      body: HorizonListView.children(
          padding: const EdgeInsets.all(20),
          children: [
            if (!cloudReady)
              const HorizonListRow(
                  leading: Icon(Icons.cloud_off_outlined),
                  title: Text('النسخ السحابي غير متاح الآن'),
                  subtitle: Text(
                      'خدمة الحسابات غير مهيأة أو التطبيق في الوضع المحلي. بياناتك المحلية لم تتأثر؛ استخدم النسخة الاحتياطية المحلية من قائمة البيانات.')),
            const HorizonListRow(
                leading: Icon(Icons.security),
                title: Text('نسخة مرتبطة بحسابك'),
                subtitle: Text(
                    'يتطلب Firebase مهيأً وحساباً موثق البريد وقواعد Firestore آمنة. لا يوجد رفع تلقائي. تُعرض التعارضات قبل الاستعادة.')),
            const SizedBox(height: 12),
            FilledButton.icon(
                onPressed: busy || !cloudReady ? null : upload,
                icon: const Icon(Icons.cloud_upload),
                label: const Text('رفع نسخة سحابية الآن')),
            const SizedBox(height: 12),
            OutlinedButton.icon(
                onPressed: busy || !cloudReady ? null : download,
                icon: const Icon(Icons.cloud_download),
                label: const Text('استعراض واستعادة نسخة سحابية')),
            const SizedBox(height: 20),
            if (busy) const LinearProgressIndicator(),
            // A live region: screen readers announce each new sync status.
            Semantics(liveRegion: true, child: Text(status)),
            const SizedBox(height: 20),
            const Text(
                'تنبيه: ملفات الصوت والفيديو الأصلية ليست ضمن النسخة. عند استخدام جهاز آخر، سجّل الدخول بالحساب نفسه ثم اختر الاستعادة يدوياً.'),
          ]));
}
