import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'widgets/academy_snow_scope.dart';
import 'package:flutter/material.dart';

import '../../app/widgets/horizon_motion_list.dart';
import '../../core/academy/media_viewing_history.dart';
import '../../core/academy/learning_hall_video_observation.dart';
import '../../core/academy/academy_curriculum.dart';
import 'lesson_reading_screen.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/storage/local_store.dart';
import '../workspace/media_studio.dart';

import '../../core/errors/academy_error_text.dart';

/// Module section_03_item_06. Readings here are device-local observations,
/// not remote attendance records or proof that the entire video was watched.
class MediaViewingHistoryScreen extends StatefulWidget {
  const MediaViewingHistoryScreen({super.key, required this.store});
  final LocalStore store;

  @override
  State<MediaViewingHistoryScreen> createState() =>
      _MediaViewingHistoryScreenState();
}

class _MediaViewingHistoryScreenState extends State<MediaViewingHistoryScreen> {
  String query = '';
  bool showArchived = false;
  bool saving = false;

  String _duration(int ms) => MediaViewingHistory.formatDuration(ms);

  void _notice(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _update(String id, {bool? archived, bool remove = false}) async {
    if (saving) return;
    final confirm = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text(remove
                  ? 'حذف سجل المشاهدة المحلي؟'
                  : archived == true
                      ? 'أرشفة سجل المشاهدة؟'
                      : 'استعادة سجل المشاهدة؟'),
              content: const Text(
                  'لن يتغير ملف الفيديو أو مشروع المحاضرة أو نتائج الاختبارات. '
                  'الحذف يلغي سجل المشاهدة المحلي نفسه فقط.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('تأكيد')),
              ],
            ));
    if (confirm != true || !mounted) return;
    setState(() => saving = true);
    try {
      final previous = widget.store.read(MediaViewingHistory.key);
      final records = widget.store.readRecords(MediaViewingHistory.key);
      final next = remove
          ? MediaViewingHistory.remove(records, id)
          : MediaViewingHistory.setArchived(records, id, archived!);
      await widget.store.writeRecordsBatch({MediaViewingHistory.key: next},
          expectedRaw: {MediaViewingHistory.key: previous});
      _notice('حُفظ التغيير محليًا.');
    } catch (e) {
      _notice('لم يُغيّر السجل: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _removeVideo(String id) async {
    if (saving) return;
    final answer = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('حذف سجل فيديو الدرس من الجهاز؟'),
              content: const Text(
                  'لن تُحذف مادة الدرس أو الملاحظات النصية أو أي نتائج رسمية. '
                  'ستُحذف علامات الفيديو وموضع توقفه المحليان فقط.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('حذف محلي')),
              ],
            ));
    if (answer != true || !mounted) return;
    setState(() => saving = true);
    try {
      final previous = widget.store.read(LearningHallVideoObservation.key);
      final records =
          widget.store.readRecords(LearningHallVideoObservation.key);
      final next = LearningHallVideoObservation.remove(records, id);
      await widget.store.writeRecordsBatch(
          {LearningHallVideoObservation.key: next},
          expectedRaw: {LearningHallVideoObservation.key: previous});
      _notice('حُذف سجل فيديو الدرس المحلي.');
    } catch (e) {
      _notice('لم يتغير السجل: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) {
    return Scaffold(
      appBar: AcademyAppBar(title: const Text('تتبع مشاهدة المحاضرات')),
      body: SafeArea(
          child: ValueListenableBuilder<int>(
        valueListenable: widget.store.revision,
        builder: (context, _, __) {
          try {
            final entries = widget.store.readRecords(MediaViewingHistory.key);
            final problems = MediaViewingHistory.validate(entries);
            if (problems.isNotEmpty) throw FormatException(problems.first);
            final lessonVideos =
                widget.store.readRecords(LearningHallVideoObservation.key);
            final videoIssues =
                LearningHallVideoObservation.validate(lessonVideos);
            if (videoIssues.isNotEmpty) {
              throw FormatException(videoIssues.first);
            }
            final catalog =
                widget.store.readRecords(AcademyCurriculum.nodesKey);
            final catalogIssues = AcademyCurriculum.validateNodes(catalog);
            if (catalogIssues.isNotEmpty) {
              throw FormatException(catalogIssues.first);
            }
            lessonVideos.sort((a, b) =>
                (b['updatedAt'] as String).compareTo(a['updatedAt'] as String));
            final lessonMatches = lessonVideos
                .where((row) => (row['title'] as String)
                    .toLowerCase()
                    .contains(query.trim().toLowerCase()))
                .toList();
            final lessonWatched = lessonVideos.fold<int>(
                0, (sum, row) => sum + (row['watchedMs'] as int));
            final availableProjects = <String>{};
            try {
              availableProjects.addAll(widget.store
                  .readRecords('stage3_media_projects')
                  .map((project) => project['id']?.toString() ?? ''));
            } catch (_) {
              /* Keep history readable if project data is damaged. */
            }
            entries.sort((a, b) =>
                (b['updatedAt'] as String).compareTo(a['updatedAt'] as String));
            final filtered = MediaViewingHistory.filterRows(entries,
                archived: showArchived, query: query);
            final totalMs = MediaViewingHistory.liveWatchedMs(entries);
            return HorizonListView
                .children(padding: const EdgeInsets.all(16), children: [
              HorizonPanel(
                  padding: EdgeInsets.zero,
                  variant: HorizonPanelVariant.filled,
                  child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('سجل مشاهدتك على هذا الجهاز',
                                style: Theme.of(context).textTheme.titleLarge),
                            const SizedBox(height: 6),
                            const Text(
                                'الزمن محسوب من مقاطع تشغيل مرصودة محليًا، وليس إقرار حضور أو إثبات إتقان. '
                                'لا تُحفظ ملفات الفيديو نفسها.'),
                            const SizedBox(height: 10),
                            HorizonFlow(spacing: 8, children: [
                              HorizonInfoChip(
                                  label: Text('السجلات: ${entries.length}')),
                              HorizonInfoChip(
                                  label: Text(
                                      'زمن تشغيل المحاضرات: ${_duration(totalMs)}')),
                              HorizonInfoChip(
                                  label: Text(
                                      'فيديوهات الدروس المرصودة: ${lessonVideos.length}')),
                              HorizonInfoChip(
                                  label: Text(
                                      'زمن تشغيل فيديوهات الدروس: ${_duration(lessonWatched)}')),
                            ]),
                          ]))),
              const SizedBox(height: 12),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  decoration: const InputDecoration(
                      labelText: 'بحث عن محاضرة أو ملف',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder()),
                  onChanged: (v) => setState(() => query = v)),
              SwitchListTile(
                  title: const Text('إظهار السجلات المؤرشفة'),
                  value: showArchived,
                  onChanged:
                      saving ? null : (v) => setState(() => showArchived = v)),
              if (lessonMatches.isNotEmpty) ...[
                Text('فيديوهات الدروس المباشرة',
                    style: Theme.of(context).textTheme.titleMedium),
                const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child:
                        Text('مشاهدة مرصودة محليًا؛ القفز والتوقف لا يحتسبان، '
                            'ولا تعد هذه السجلات إثبات حضور أو درجات.')),
                for (final row in lessonMatches)
                  HorizonPanel(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(row['title'] as String,
                                style: Theme.of(context).textTheme.titleMedium),
                            Text(
                                'زمن تشغيل مرصود: ${_duration(row['watchedMs'] as int)} · '
                                'توقف عند: ${_duration(row['positionMs'] as int)} · '
                                'العلامات: ${(row['bookmarks'] as List).length}'),
                            const SizedBox(height: 7),
                            HorizonFlow(spacing: 8, children: [
                              OutlinedButton.icon(
                                  onPressed: saving ||
                                          !AcademyCurriculum.isVisible(
                                              row['lessonId'] as String,
                                              catalog)
                                      ? null
                                      : () => Navigator.push<void>(
                                          context,
                                          MaterialPageRoute(
                                              builder: (_) =>
                                                  LessonReadingScreen(
                                                      store: widget.store,
                                                      lessonId: row['lessonId']
                                                          as String))),
                                  icon: const Icon(Icons.play_arrow_outlined),
                                  label:
                                      const Text('فتح الدرس واستئناف الفيديو')),
                              TextButton.icon(
                                  onPressed: saving
                                      ? null
                                      : () => _removeVideo(row['id'] as String),
                                  icon:
                                      const Icon(Icons.delete_outline_rounded),
                                  label: const Text('حذف السجل المحلي')),
                            ]),
                          ])),
                const Divider(height: 28),
              ],
              if (filtered.isEmpty && lessonMatches.isEmpty)
                const HorizonEmptyState(
                    icon: Icons.search_off_outlined,
                    title: 'لا توجد جلسات مطابقة',
                    body: 'افتح فيديو درس أو مشروع محاضرة ثم ابدأ التشغيل.'),
              if (filtered.isNotEmpty)
                Text('مشاريع المحاضرات المحلية',
                    style: Theme.of(context).textTheme.titleMedium),
              for (final row in filtered)
                HorizonPanel(
                    padding: EdgeInsets.zero,
                    child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              HorizonListRow(
                                  leading:
                                      const Icon(Icons.ondemand_video_outlined),
                                  title: Text(row['title'] as String),
                                  subtitle: Text(
                                      '${row['sourceName']}\nآخر مشاهدة: ${row['updatedAt']}'),
                                  isThreeLine: true),
                              LinearProgressIndicator(
                                  value: (row['positionMs'] as int) /
                                      (row['durationMs'] as int),
                                  minHeight: 6),
                              const SizedBox(height: 8),
                              Text(
                                  'موضع التوقف: ${_duration(row['positionMs'] as int)} / '
                                  '${_duration(row['durationMs'] as int)} · زمن تشغيل مرصود: '
                                  '${_duration(row['watchedMs'] as int)}'),
                              const SizedBox(height: 8),
                              Wrap(spacing: 8, runSpacing: 8, children: [
                                if (!availableProjects
                                    .contains(row['projectId']))
                                  const Text(
                                      'مشروع المحاضرة المرجعي غير موجود على هذا الجهاز؛ السجل محفوظ. '),
                                OutlinedButton.icon(
                                    onPressed: saving ||
                                            !availableProjects
                                                .contains(row['projectId'])
                                        ? null
                                        : () => Navigator.of(context).push(
                                            MaterialPageRoute<void>(
                                                builder: (_) => MediaStudio(
                                                    store: widget.store,
                                                    initialProjectId:
                                                        row['projectId']
                                                            as String,
                                                    initialSeekSeconds:
                                                        (row['positionMs']
                                                                as int) ~/
                                                            1000))),
                                    icon: const Icon(Icons.play_arrow_outlined),
                                    label: const Text('فتح مشروع المحاضرة')),
                                OutlinedButton.icon(
                                    onPressed: saving
                                        ? null
                                        : () => _update(row['id'] as String,
                                            archived: row['archived'] != true),
                                    icon: Icon(row['archived'] == true
                                        ? Icons.unarchive_outlined
                                        : Icons.archive_outlined),
                                    label: Text(row['archived'] == true
                                        ? 'استعادة'
                                        : 'أرشفة')),
                                if (row['archived'] == true)
                                  TextButton.icon(
                                      onPressed: saving
                                          ? null
                                          : () => _update(row['id'] as String,
                                              remove: true),
                                      icon: const Icon(Icons.delete_outline),
                                      label: const Text('حذف السجل')),
                              ]),
                            ]))),
            ]);
          } catch (e) {
            return Center(
                child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: SelectableText(
                        'تعذرت قراءة السجلات؛ لم تُستبدل البيانات: ${describeError(e)}')));
          }
        },
      )),
    );
  }
}
