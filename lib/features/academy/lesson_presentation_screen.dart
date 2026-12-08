import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import 'widgets/academy_snow_scope.dart';
import '../../app/widgets/academy_ui_kit.dart';
import '../../app/widgets/academy_select_field.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/academy/academy_curriculum.dart';
import '../../core/academy/lesson_presentation.dart';
import '../../core/storage/local_store.dart';
import '../../app/widgets/horizon_motion_surface.dart';
import 'lesson_reading_screen.dart';

import '../../core/errors/academy_error_text.dart';

/// A real, lightweight interactive presentation of locally published lesson
/// paragraphs. Does not claim PPTX import, AI media generation, or cloud access.
class LessonPresentationScreen extends StatefulWidget {
  const LessonPresentationScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<LessonPresentationScreen> createState() =>
      _LessonPresentationScreenState();
}

class _LessonPresentationScreenState extends State<LessonPresentationScreen> {
  String? selectedId, error;
  int index = 0;
  bool showOverview = true;
  @override
  void initState() {
    super.initState();
    widget.store.revision.addListener(_refresh);
  }

  @override
  void dispose() {
    widget.store.revision.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _refreshFromStorage() {
    try {
      final saved = widget.store.readRecords(AcademyCurriculum.nodesKey);
      final lessonCount = LessonPresentation.lessons(saved).length;
      if (!mounted) return;
      setState(() => error = null); // build re-reads saved slides and selection
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'أُعيدت قراءة $lessonCount درس من بيانات الأكاديمية المحلية')));
    } catch (exception) {
      if (!mounted) return;
      setState(() => error = describeError(exception));
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذرت إعادة قراءة الدروس المحفوظة')));
    }
  }

  void _move(int delta, int length) =>
      setState(() => index = LessonPresentation.move(index, delta, length));

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    List<Map<String, dynamic>> available;
    List<String> slides = const [];
    Map<String, dynamic>? selected;
    try {
      final nodes = widget.store.readRecords(AcademyCurriculum.nodesKey);
      final issues = AcademyCurriculum.validateNodes(nodes);
      if (issues.isNotEmpty) throw FormatException(issues.first);
      available = LessonPresentation.lessons(nodes);
      if (!available.any((n) => n['id'] == selectedId)) {
        selectedId =
            available.isEmpty ? null : available.first['id'].toString();
        index = 0;
      }
      if (selectedId != null) {
        selected = available.firstWhere((n) => n['id'] == selectedId);
        slides = LessonPresentation.slides(selectedId!, nodes);
      }
      if (index >= slides.length) index = 0;
      error = null;
    } catch (e) {
      error = 'تعذّر قراءة المحتوى دون تغييره: ${describeError(e)}';
      available = const [];
    }
    final current = selected;
    // Published lessons can contain no paragraphs. Never index slides[0]
    // or divide by zero for that valid empty-content state.
    final hasSlides = slides.isNotEmpty;
    return Scaffold(
      appBar:
          AcademyAppBar(title: const Text('قاعة العروض التفاعلية'), actions: [
        IconButton(
            tooltip: 'إظهار قائمة الشرائح',
            icon: Icon(showOverview
                ? Icons.view_carousel_rounded
                : Icons.view_list_rounded),
            onPressed: () => setState(() => showOverview = !showOverview)),
      ]),
      body: error != null
          ? Center(child: SelectableText(error!))
          : available.isEmpty
              ? const Center(
                  child: Padding(
                      padding: EdgeInsets.all(28),
                      child: Text(
                          'لا توجد دروس منشورة لعرضها. أنشئ درساً ذا محتوى، ثم انشره من استوديو الأكاديمية.')))
              : !hasSlides
                  ? Center(
                      child: Padding(
                          padding: const EdgeInsets.all(24),
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.slideshow_outlined,
                                size: 48, color: scheme.primary),
                            const SizedBox(height: 12),
                            const Text(
                                'الدرس المحدد لا يحتوي على شرائح نصية بعد.'),
                            const SizedBox(height: 12),
                            ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 420),
                                child: AcademySelectField<String>(
                                    label: 'اختيار درس آخر',
                                    icon: Icons.school_outlined,
                                    value: selectedId,
                                    options: {
                                      for (final lesson in available)
                                        lesson['id'].toString():
                                            lesson['title'].toString()
                                    },
                                    onChanged: (id) => setState(() {
                                          selectedId = id;
                                          index = 0;
                                        }))),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                                onPressed: _refreshFromStorage,
                                icon: const Icon(Icons.refresh_rounded),
                                label: const Text('إعادة قراءة الدروس')),
                          ])))
                  : SafeArea(
                      child: HorizonListView.children(
                          padding: const EdgeInsets.all(16),
                          children: [
                          AcademySelectField<String>(
                              label: 'الدرس المنشور',
                              icon: Icons.school_outlined,
                              value: selectedId,
                              options: {
                                for (final lesson in available)
                                  lesson['id'].toString():
                                      lesson['title'].toString()
                              },
                              onChanged: (id) => setState(() {
                                    selectedId = id;
                                    index = 0;
                                  })),
                          const SizedBox(height: 12),
                          Text(
                              'محتوى أصلي نصي محفوظ محلياً، يُعرض على هيئة شرائح تفاعلية. '
                              'لا تدعم هذه القاعة استيراد PowerPoint أو فيديو مولد.',
                              style: theme.textTheme.bodySmall),
                          const SizedBox(height: 14),
                          Semantics(
                              label: 'الشريحة ${index + 1} من ${slides.length}',
                              child: ClipRRect(
                                borderRadius:
                                    AcademyDesignMetrics.scaled(context, 26),
                                child: Container(
                                  constraints:
                                      const BoxConstraints(minHeight: 250),
                                  decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                          begin: Alignment.topRight,
                                          end: Alignment.bottomLeft,
                                          colors: [
                                        scheme.primaryContainer,
                                        scheme.surfaceContainerHigh
                                      ])),
                                  padding: const EdgeInsets.all(22),
                                  child: AnimatedSwitcher(
                                      duration: MediaQuery.disableAnimationsOf(
                                              context)
                                          ? Duration.zero
                                          : const Duration(milliseconds: 270),
                                      switchInCurve: Curves.easeOutCubic,
                                      child: Column(
                                          key: ValueKey('$selectedId::$index'),
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Text(
                                                'الشريحة ${index + 1} / ${slides.length}',
                                                style:
                                                    theme.textTheme.labelLarge),
                                            const SizedBox(height: 20),
                                            SelectableText(slides[index],
                                                style: theme
                                                    .textTheme.titleLarge
                                                    ?.copyWith(height: 1.65)),
                                            const SizedBox(height: 22),
                                            Text(
                                                current?['outcome']
                                                        ?.toString() ??
                                                    '',
                                                style:
                                                    theme.textTheme.bodySmall),
                                          ])),
                                ),
                              )),
                          const SizedBox(height: 12),
                          LinearProgressIndicator(
                              value: (index + 1) / slides.length,
                              minHeight: 8,
                              borderRadius:
                                  AcademyDesignMetrics.scaled(context, 12)),
                          const SizedBox(height: 12),
                          Row(children: [
                            Expanded(
                                child: OutlinedButton.icon(
                                    onPressed: index == 0
                                        ? null
                                        : () => _move(-1, slides.length),
                                    icon:
                                        const Icon(Icons.arrow_forward_rounded),
                                    label: const Text('السابق'))),
                            const SizedBox(width: 12),
                            Expanded(
                                child: FilledButton.icon(
                                    onPressed: index == slides.length - 1
                                        ? null
                                        : () => _move(1, slides.length),
                                    icon: const Icon(Icons.arrow_back_rounded),
                                    label: const Text('التالي'))),
                          ]),
                          if (showOverview) ...[
                            const SizedBox(height: 14),
                            const AcademySectionHeader(
                                title: 'انتقال سريع بين الشرائح',
                                icon: Icons.view_carousel_outlined),
                            const SizedBox(height: 8),
                            Wrap(spacing: 8, runSpacing: 8, children: [
                              for (var i = 0; i < slides.length; i++)
                                HorizonMotionSurface(
                                    accent: scheme.primary,
                                    radius: 18,
                                    child: ChoiceChip(
                                        label: Text('${i + 1}'),
                                        selected: index == i,
                                        onSelected: (_) =>
                                            setState(() => index = i))),
                            ]),
                          ],
                          const SizedBox(height: 12),
                          if (current != null)
                            FilledButton.tonalIcon(
                                onPressed: () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                        builder: (_) => LessonReadingScreen(
                                            store: widget.store,
                                            lessonId:
                                                current['id'].toString()))),
                                icon: const Icon(Icons.edit_note_outlined),
                                label: const Text(
                                    'فتح قارئ الدرس وحفظ ملاحظات مرتبطة بالمصدر')),
                        ])),
    );
  }
}
