import '../../../app/widgets/horizon_flow.dart';
import '../../../app/widgets/academy_design_metrics.dart';
import '../../../app/widgets/discard_changes_guard.dart';
import '../../../app/widgets/horizon_motion_list.dart';
import 'package:flutter/services.dart';
import '../../../core/home/student_dashboard_profile.dart';
import '../../../app/widgets/academy_select_field.dart';
import 'package:flutter/material.dart';
import '../../../app/horizon_theme_extension.dart';

import '../../../core/home/dashboard_layout.dart';
import '../../../core/home/student_visual_settings.dart';

import '../../../core/errors/academy_error_text.dart';

/// Full-page, responsive customization studio. It only edits a draft; the
/// parent owns persistence so cancelling cannot overwrite saved preferences.
class StudentCustomizationResult {
  const StudentCustomizationResult(this.layout, this.visual);
  final List<Map<String, dynamic>> layout;
  final StudentVisualSettings visual;
}

class StudentCustomizationStudio extends StatefulWidget {
  const StudentCustomizationStudio(
      {super.key,
      required this.initialLayout,
      required this.initialVisual,
      this.onRefresh});
  final List<Map<String, dynamic>> initialLayout;
  final StudentVisualSettings initialVisual;

  /// Reads actual stored dashboard data without saving the customization draft.
  final Future<void> Function()? onRefresh;

  @override
  State<StudentCustomizationStudio> createState() =>
      _StudentCustomizationStudioState();
}

class _StudioSnapshot {
  _StudioSnapshot(List<Map<String, dynamic>> layout, this.visual)
      : layout = [
          for (final item in layout) {...item}
        ];
  final List<Map<String, dynamic>> layout;
  final StudentVisualSettings visual;
}

class _StudentCustomizationStudioState
    extends State<StudentCustomizationStudio> {
  late List<Map<String, dynamic>> _draft;
  late StudentVisualSettings _visual;
  String _previewDevice = 'desktop';
  int _selectedTab = 0;
  bool get _changed =>
      DashboardLayout.encode(_draft) !=
          DashboardLayout.encode(widget.initialLayout) ||
      _visual.encode() != widget.initialVisual.encode();
  final List<_StudioSnapshot> _undo = [];
  final List<_StudioSnapshot> _redo = [];
  bool _showPreviewLabels = true;
  bool _refreshing = false;
  String? _refreshNotice;

  _StudioSnapshot get _snapshot => _StudioSnapshot(_draft, _visual);

  void _restore(_StudioSnapshot snapshot) {
    _draft = [
      for (final item in snapshot.layout) {...item}
    ];
    _visual = snapshot.visual;
  }

  void _undoChange() {
    if (_undo.isEmpty) return;
    setState(() {
      _redo.add(_snapshot);
      _restore(_undo.removeLast());
    });
  }

  void _redoChange() {
    if (_redo.isEmpty) return;
    setState(() {
      _undo.add(_snapshot);
      _restore(_redo.removeLast());
    });
  }

  void _applyPreset(String preset) {
    _update(() {
      final ordered = switch (preset) {
        'focus' => [
            'plan',
            'upcoming',
            'next',
            'resume',
            'urgent',
            'goals',
            'summary',
            'progress',
            'week',
            'shortcuts',
            'recent'
          ],
        'analytics' => [
            'summary',
            'progress',
            'week',
            'recent',
            'goals',
            'next',
            'resume',
            'plan',
            'upcoming',
            'urgent',
            'shortcuts'
          ],
        _ => DashboardLayout.sections.keys.toList(),
      };
      final map = {for (final row in _draft) row['id'] as String: row};
      _draft = [
        for (final id in ordered)
          {
            ...map[id]!,
            'visible':
                preset == 'focus' ? !{'week', 'recent'}.contains(id) : true,
          }
      ];
    });
  }

  // onReorderItem supplies the insertion index after removing the old item.
  // Do not subtract one here: the legacy onReorder callback required that.
  void _reorderSections(int oldIndex, int newIndex) {
    if (oldIndex == newIndex ||
        oldIndex < 0 ||
        oldIndex >= _draft.length ||
        newIndex < 0 ||
        newIndex >= _draft.length) {
      return;
    }
    _update(() {
      final row = _draft.removeAt(oldIndex);
      _draft.insert(newIndex, row);
    });
  }

  Color get _navy => HorizonThemeExtension.of(context).heroStart;
  Color get _blue => Theme.of(context).colorScheme.primary;
  Color get _cyan => HorizonThemeExtension.of(context).accent;

  @override
  void initState() {
    super.initState();
    _draft = DashboardLayout.normalize(widget.initialLayout);
    _visual = widget.initialVisual;
  }

  Future<void> _refreshData() async {
    if (_refreshing) return;
    if (widget.onRefresh == null) {
      setState(() => _refreshNotice =
          'تحديث البيانات متاح عند فتح الاستوديو من لوحة الطالب');
      return;
    }
    setState(() {
      _refreshing = true;
      _refreshNotice = null;
    });
    try {
      await widget.onRefresh!();
      if (mounted) {
        setState(() =>
            _refreshNotice = 'تم تحديث بيانات لوحة الطالب من السجلات المحفوظة');
      }
    } catch (error) {
      if (mounted) {
        setState(() =>
            _refreshNotice = 'تعذّر تحديث البيانات: ${describeError(error)}');
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  void _update(VoidCallback action) => setState(() {
        _undo.add(_snapshot);
        if (_undo.length > 30) _undo.removeAt(0);
        _redo.clear();
        action();
      });

  void _reset() => _update(() {
        _draft = DashboardLayout.defaults();
        _visual = const StudentVisualSettings();
      });

  Future<void> _exportProfile() async {
    await Clipboard.setData(ClipboardData(
        text: StudentDashboardProfile.serialize(_draft, _visual)));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('تم نسخ ملف تخصيص اللوحة؛ لا يتضمن بيانات الطالب')));
  }

  Future<void> _importProfile() async {
    final controller = TextEditingController();
    try {
      final pasted = await Clipboard.getData('text/plain');
      controller.text = pasted?.text ?? '';
      if (!mounted) return;
      final raw = await showSettledDialog<String>(
          context: context,
          builder: (dialogContext) => DiscardChangesGuard(
              controllers: [controller],
              child: AlertDialog(
                  title: const Text('استيراد تخصيص لوحة الطالب'),
                  content: SizedBox(
                      width: 520,
                      child: TextField(
                          controller: controller,
                          maxLines: 8,
                          minLines: 4,
                          maxLength: StudentDashboardProfile.maxBytes,
                          decoration: const InputDecoration(
                              border: OutlineInputBorder(),
                              labelText: 'الصق ملف JSON المنسوخ'))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () =>
                            Navigator.pop(dialogContext, controller.text),
                        child: const Text('معاينة الاستيراد')),
                  ])));
      if (raw == null || !mounted) return;
      final imported = StudentDashboardProfile.parse(raw);
      final confirm = await showSettledDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
                  title: const Text('تطبيق التخصيص المستورد؟'),
                  content: Text('سيتم استبدال مسودة التصميم الحالية بـ '
                      '${DashboardLayout.visibleOnly(imported.layout).length} قسم ظاهر. '
                      'لن تُحفظ التغييرات على الجهاز حتى تضغط «حفظ».'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        child: const Text('رجوع')),
                    FilledButton(
                        onPressed: () => Navigator.pop(dialogContext, true),
                        child: const Text('تطبيق على المسودة')),
                  ]));
      if (confirm == true && mounted) {
        _update(() {
          _draft = imported.layout;
          _visual = imported.visual;
        });
      }
    } on FormatException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('تعذر الاستيراد: ${error.message}')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('تعذر قراءة ملف التخصيص: ${describeError(error)}')));
      }
    } finally {
      controller.dispose();
    }
  }

  void _commit() => Navigator.of(context).pop(
      StudentCustomizationResult(DashboardLayout.normalize(_draft), _visual));

  Future<void> _cancel() async {
    if (!_changed) {
      Navigator.of(context).pop();
      return;
    }
    final discard = await showSettledDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('إلغاء التخصيص؟'),
              content: const Text(
                  'ستُلغى جميع التغييرات غير المحفوظة، وستبقى إعداداتك السابقة كما هي.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('متابعة التعديل')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('إلغاء التغييرات')),
              ],
            ));
    if (discard == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final compact = size.width < 950;
    return PopScope(
        canPop: !_changed,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _cancel();
        },
        child: Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          body: SafeArea(
              child: Column(children: [
            _header(compact),
            Expanded(child: LayoutBuilder(builder: (context, bounds) {
              if (bounds.maxWidth >= 1230) {
                // Only the selected workspace is built. Previously all three
                // full editors stayed visible and the navigation looked broken.
                return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(width: 240, child: _navigation()),
                        const SizedBox(width: 16),
                        Expanded(
                            child: SingleChildScrollView(
                          key: ValueKey('studio-tab-$_selectedTab'),
                          child: switch (_selectedTab) {
                            0 => _sectionEditor(),
                            1 => _appearanceEditor(),
                            _ => _preview(),
                          },
                        )),
                      ],
                    ));
              }
              return ListView(padding: const EdgeInsets.all(12), children: [
                _navigation(horizontal: true),
                const SizedBox(height: 12),
                if (_selectedTab == 0) _sectionEditor(),
                if (_selectedTab == 1) _appearanceEditor(),
                if (_selectedTab == 2) _preview(),
                const SizedBox(height: 24),
              ]);
            })),
            _footer(compact),
          ])),
        ));
  }

  Widget _header(bool compact) => Container(
        padding:
            EdgeInsets.symmetric(horizontal: compact ? 12 : 24, vertical: 13),
        decoration: BoxDecoration(
            gradient: LinearGradient(colors: [
          Color.lerp(const Color(0xFF061D49), _navy, .35)!,
          Color.lerp(const Color(0xFF061D49), _blue, .64)!,
          Color.lerp(const Color(0xFF061D49), _cyan, .32)!
        ])),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            IconButton(
                onPressed: _cancel,
                tooltip: 'إغلاق وإلغاء التغييرات',
                icon: const Icon(Icons.close_rounded, color: Colors.white)),
            const SizedBox(width: 10),
            Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                    borderRadius: AcademyDesignMetrics.scaled(context, 14),
                    gradient: LinearGradient(colors: [_cyan, _blue])),
                child: const Icon(Icons.dashboard_customize_rounded,
                    color: Colors.white, size: 30)),
            const SizedBox(width: 12),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('استوديو تخصيص لوحة الطالب',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: compact ? 19 : 27)),
                  if (!compact)
                    const Text(
                        'تحكم بالأقسام والمظهر والتخطيط، وشاهد التغييرات قبل حفظها',
                        style: TextStyle(color: Color(0xFFDBF4FF))),
                ])),
            if (!compact)
              const Icon(Icons.auto_awesome_rounded, color: Color(0xFF7CEDFF)),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 9, runSpacing: 7, children: [
            FilledButton.tonalIcon(
                onPressed: () => setState(() => _selectedTab = 2),
                icon: const Icon(Icons.visibility_outlined),
                label: const Text('معاينة فورية')),
            OutlinedButton.icon(
                onPressed: _refreshing ? null : _refreshData,
                style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: BorderSide(color: _cyan)),
                icon: _refreshing
                    ? const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.sync_rounded),
                label: const Text('تحديث بيانات لوحة الطالب')),
            if (_changed) const Chip(label: Text('تعديلات غير محفوظة')),
          ]),
          if (_refreshNotice != null)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_refreshNotice!,
                    style: const TextStyle(color: Colors.white))),
        ]),
      );

  Widget _navigation({bool horizontal = false}) {
    const options = [
      (Icons.layers_outlined, 'إدارة الأقسام'),
      (Icons.palette_outlined, 'المظهر والتخطيط'),
      (Icons.visibility_outlined, 'معاينة اللوحة'),
    ];
    final buttons = [
      for (int i = 0; i < options.length; i++)
        Padding(
            padding: const EdgeInsets.only(bottom: 6, left: 6),
            child: _navButton(i, options[i].$1, options[i].$2)),
    ];
    if (horizontal) return Wrap(spacing: 6, runSpacing: 6, children: buttons);
    return _panel(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('إعدادات اللوحة',
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
      const SizedBox(height: 16),
      ...buttons,
      const Divider(),
      Text('التعديلات غير محفوظة حتى تضغط حفظ',
          style: Theme.of(context).textTheme.bodySmall)
    ]));
  }

  Widget _navButton(int index, IconData icon, String label) =>
      FilledButton.tonalIcon(
          style: FilledButton.styleFrom(
              backgroundColor: _selectedTab == index
                  ? _blue
                  : Theme.of(context).colorScheme.surfaceContainerHigh,
              foregroundColor: _selectedTab == index
                  ? Theme.of(context).colorScheme.onPrimary
                  : Theme.of(context).colorScheme.onSurface,
              padding:
                  const EdgeInsets.symmetric(vertical: 16, horizontal: 10)),
          onPressed: () => setState(() => _selectedTab = index),
          icon: Icon(icon, size: 18),
          label: Text(label));

  Widget _panel({required Widget child}) => Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
            gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [
                  Theme.of(context).colorScheme.surface,
                  Theme.of(context).colorScheme.surfaceContainerLow
                ]),
            borderRadius: AcademyDesignMetrics.scaled(context, 22),
            border:
                Border.all(color: Theme.of(context).colorScheme.outlineVariant),
            boxShadow: [
              BoxShadow(
                  color: _blue.withValues(alpha: .08),
                  blurRadius: 22,
                  offset: const Offset(0, 8))
            ]),
        child: child,
      );

  Widget _sectionEditor() => _panel(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const _SectionTitle(Icons.layers_rounded, 'إدارة الأقسام وترتيبها',
            'إظهار أو إخفاء الأقسام مع تغيير ترتيبها وحجمها'),
        const SizedBox(height: 12),
        HorizonFlow(spacing: 7, runSpacing: 7, children: [
          OutlinedButton.icon(
              onPressed: _exportProfile,
              icon: const Icon(Icons.ios_share_outlined),
              label: const Text('تصدير تصميم اللوحة')),
          OutlinedButton.icon(
              onPressed: _importProfile,
              icon: const Icon(Icons.file_download_outlined),
              label: const Text('استيراد تصميم اللوحة')),
          OutlinedButton.icon(
              onPressed: () => _applyPreset('focus'),
              icon: const Icon(Icons.center_focus_strong_outlined),
              label: const Text('وضع الدراسة')),
          OutlinedButton.icon(
              onPressed: () => _applyPreset('analytics'),
              icon: const Icon(Icons.query_stats_rounded),
              label: const Text('وضع التحليل')),
          OutlinedButton.icon(
              onPressed: () => _applyPreset('all'),
              icon: const Icon(Icons.dashboard_outlined),
              label: const Text('الوضع الشامل')),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          const Expanded(
              child: Text('اسحب المقبض لترتيب الأقسام، أو استخدم الأسهم.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF42658C)))),
          IconButton(
              tooltip: 'تراجع عن آخر تغيير',
              onPressed: _undo.isEmpty ? null : _undoChange,
              icon: const Icon(Icons.undo_rounded)),
          IconButton(
              tooltip: 'إعادة التغيير',
              onPressed: _redo.isEmpty ? null : _redoChange,
              icon: const Icon(Icons.redo_rounded)),
        ]),
        ReorderableListView.builder(
          buildDefaultDragHandles: false,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _draft.length,
          onReorderItem: _reorderSections,
          itemBuilder: (context, index) => _sectionRow(index),
        ),
        const SizedBox(height: 8),
        const Text(
            'إخفاء القسم لا يحذف أي بيانات. الترتيب محفوظ فقط بعد الضغط على حفظ.',
            style: TextStyle(color: Color(0xFF42658C), fontSize: 12)),
      ]));

  Widget _sectionRow(int index) {
    final entry = _draft[index];
    final id = entry['id'] as String;
    final visible = entry['visible'] == true;
    final halfAllowed = DashboardLayout.halfAllowed.contains(id);
    return Container(
      key: ValueKey('section_$id'),
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
          color: visible ? const Color(0xFFEFF6FF) : const Color(0xFFF4F5F9),
          borderRadius: AcademyDesignMetrics.scaled(context, 12)),
      child: Row(children: [
        ReorderableDragStartListener(
            index: index,
            child: const Padding(
                padding: EdgeInsets.all(5),
                child: Tooltip(
                    message: 'اسحب لتغيير الترتيب',
                    child: Icon(Icons.drag_indicator_rounded,
                        color: Color(0xFF075EE0))))),
        Switch(
            value: visible,
            onChanged: (value) => _update(
                () => _draft = DashboardLayout.setVisible(_draft, id, value))),
        Expanded(
            child: Text(DashboardLayout.labelOf(id),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w700))),
        if (halfAllowed)
          IconButton(
              tooltip: 'نصف العرض على الشاشات الكبيرة',
              icon: Icon(
                  entry['width'] == 'half'
                      ? Icons.view_column_rounded
                      : Icons.crop_landscape_outlined,
                  size: 17),
              onPressed: () => _update(() => _draft = DashboardLayout.setWidth(
                  _draft, id, entry['width'] == 'half' ? 'full' : 'half'))),
        IconButton(
            tooltip: 'تحريك لأعلى',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.keyboard_arrow_up, size: 19),
            onPressed: index == 0
                ? null
                : () => _update(
                    () => _draft = DashboardLayout.move(_draft, id, -1))),
        IconButton(
            tooltip: 'تحريك لأسفل',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.keyboard_arrow_down, size: 19),
            onPressed: index == _draft.length - 1
                ? null
                : () => _update(
                    () => _draft = DashboardLayout.move(_draft, id, 1))),
      ]),
    );
  }

  Widget _appearanceEditor() => _panel(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const _SectionTitle(Icons.palette_rounded, 'المظهر والهوية',
            'اختيارات العرض مرتبطة بإعدادات الطالب المحفوظة'),
        const SizedBox(height: 18),
        const Text('سمة الألوان',
            style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Wrap(spacing: 9, children: [
          _colorOption('ocean', const Color(0xFF0077E5), 'أزرق سماوي'),
          _colorOption('emerald', const Color(0xFF0AB39C), 'زمردي'),
          _colorOption('violet', const Color(0xFF8052E7), 'بنفسجي'),
        ]),
        const SizedBox(height: 18),
        const Text('كثافة التخطيط',
            style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        SegmentedButton<String>(
            showSelectedIcon: true,
            segments: const [
              ButtonSegment(value: 'comfortable', label: Text('مريحة')),
              ButtonSegment(value: 'balanced', label: Text('متوازنة')),
              ButtonSegment(value: 'compact', label: Text('مكثفة')),
            ],
            selected: {_visual.density},
            onSelectionChanged: (v) =>
                _update(() => _visual = _visual.copyWith(density: v.first))),
        const SizedBox(height: 14),
        const Text('عدد الأنشطة الأخيرة',
            style: TextStyle(fontWeight: FontWeight.w800)),
        AcademySelectField<int>(
            label: 'عدد الأنشطة الأخيرة',
            icon: Icons.history_rounded,
            value: _visual.activityLimit,
            options: {
              for (final n in [3, 5, 10, 20, 30]) n: '$n أنشطة'
            },
            onChanged: (n) {
              if (n != null) {
                _update(() => _visual = _visual.copyWith(activityLimit: n));
              }
            }),
        const SizedBox(height: 12),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('الرسوم البيانية واتجاهات التعلم'),
            secondary: Icon(Icons.auto_graph_rounded, color: _blue),
            value: _visual.showTrends,
            onChanged: (v) =>
                _update(() => _visual = _visual.copyWith(showTrends: v))),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('الوصول السريع'),
            secondary: Icon(Icons.bolt_rounded, color: _blue),
            value: _visual.showQuickAccess,
            onChanged: (v) =>
                _update(() => _visual = _visual.copyWith(showQuickAccess: v))),
        const Divider(height: 30),
        const _SectionTitle(
            Icons.auto_awesome_motion_rounded,
            'الحركة وسرعة الاستجابة',
            'تحكم بالتأثيرات البصرية مع مراعاة الأجهزة محدودة الإمكانات'),
        const SizedBox(height: 12),
        SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'off', label: Text('بدون')),
                  ButtonSegment(value: 'subtle', label: Text('هادئة')),
                  ButtonSegment(value: 'rich', label: Text('غنية')),
                ],
                selected: {
                  _visual.motionLevel
                },
                onSelectionChanged: (value) => _update(() =>
                    _visual = _visual.copyWith(motionLevel: value.first)))),
        const SizedBox(height: 8),
        SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('وضع الأداء الخفيف'),
            subtitle:
                const Text('تقليل حركات الانتقال للمساعدة على سرعة التنقل'),
            secondary: Icon(Icons.speed_rounded, color: _blue),
            value: _visual.performanceMode,
            onChanged: (value) => _update(
                () => _visual = _visual.copyWith(performanceMode: value))),
        const Divider(height: 30),
        const _SectionTitle(
            Icons.tips_and_updates_outlined,
            'مدة ظهور التلميحات',
            'تختفي التلميحات تلقائيًا، ويمكنك ضبط زمن بقائها'),
        const SizedBox(height: 10),
        Wrap(spacing: 7, runSpacing: 9, children: [
          for (final seconds in const [1, 2, 3, 5, 7, 10])
            ChoiceChip(
                key: ValueKey('tooltip_$seconds'),
                label: Text('$seconds ث'),
                selected: _visual.tooltipSeconds == seconds,
                onSelected: (_) => _update(
                    () => _visual = _visual.copyWith(tooltipSeconds: seconds))),
        ]),
        const Divider(),
        Row(children: [
          const Expanded(
              child: Text('تراجع أو أعد آخر التغييرات',
                  style: TextStyle(fontWeight: FontWeight.w700))),
          IconButton(
              tooltip: 'تراجع',
              onPressed: _undo.isEmpty ? null : _undoChange,
              icon: const Icon(Icons.undo_rounded)),
          IconButton(
              tooltip: 'إعادة',
              onPressed: _redo.isEmpty ? null : _redoChange,
              icon: const Icon(Icons.redo_rounded)),
        ]),
        const Text(
            'تخطيط عريض: يمكن اختيار نصف عرض الأقسام المدعومة من لوحة إدارة الأقسام.',
            style: TextStyle(fontSize: 12, color: Color(0xFF42658C))),
      ]));

  Widget _colorOption(String key, Color color, String label) => Tooltip(
      message: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(40),
        onTap: () => _update(() => _visual = _visual.copyWith(accent: key)),
        child: Container(
            width: 45,
            height: 45,
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
                border: Border.all(
                    color: _visual.accent == key ? _navy : Colors.white,
                    width: 3)),
            child: _visual.accent == key
                ? const Icon(Icons.check_rounded, color: Colors.white)
                : null),
      ));

  Widget _preview() => _panel(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const _SectionTitle(Icons.devices_rounded, 'معاينة فورية للوحة',
            'تتجدد المعاينة مباشرة أثناء تعديل الأقسام والألوان'),
        const SizedBox(height: 12),
        const Chip(
            avatar: Icon(Icons.circle, color: Color(0xFF02AE79), size: 12),
            label: Text('المعاينة نشطة • تغييراتك لم تُحفظ بعد')),
        const SizedBox(height: 12),
        SegmentedButton<String>(segments: const [
          ButtonSegment(
              value: 'desktop', icon: Icon(Icons.desktop_windows_outlined)),
          ButtonSegment(value: 'tablet', icon: Icon(Icons.tablet_mac_outlined)),
          ButtonSegment(
              value: 'phone', icon: Icon(Icons.phone_android_outlined)),
        ], selected: {
          _previewDevice
        }, onSelectionChanged: (v) => setState(() => _previewDevice = v.first)),
        const SizedBox(height: 12),
        SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('عرض أسماء الأقسام في المعاينة'),
            value: _showPreviewLabels,
            onChanged: (value) => setState(() => _showPreviewLabels = value)),
        const SizedBox(height: 12),
        Center(
          child: ConstrainedBox(
              constraints: BoxConstraints(
                  maxWidth: _previewDevice == 'phone'
                      ? 260
                      : _previewDevice == 'tablet'
                          ? 400
                          : 700),
              child: Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                      color: const Color(0xFFE9F4FF),
                      border: Border.all(color: const Color(0xFF92BEEB)),
                      borderRadius: AcademyDesignMetrics.scaled(context, 18)),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                            height: 66,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                                borderRadius:
                                    AcademyDesignMetrics.scaled(context, 12),
                                gradient: LinearGradient(colors: [
                                  _navy,
                                  _visual.accent == 'violet'
                                      ? const Color(0xFF8052E7)
                                      : _visual.accent == 'emerald'
                                          ? const Color(0xFF0AB39C)
                                          : _blue
                                ])),
                            child: const Text('مرحبًا بك في رحلتك التعليمية',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800))),
                        const SizedBox(height: 9),
                        AnimatedSize(
                          duration: _visual.performanceMode ||
                                  _visual.motionLevel == 'off'
                              ? Duration.zero
                              : Duration(
                                  milliseconds: _visual.motionLevel == 'rich'
                                      ? 300
                                      : 150),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: _previewSections(),
                        ),
                      ]))),
        ),
        const SizedBox(height: 12),
        const Text(
            'المعاينة التخطيطية تعكس ترتيب البطاقات وألوانها. الأرقام تُقرأ من سجلات الطالب عند عرض اللوحة الفعلية.',
            style: TextStyle(color: Color(0xFF42658C), fontSize: 12)),
      ]));

  /// Uses the real section width preference, not a fixed one-column mockup.
  /// The phone preview always uses one column, like the actual dashboard.
  Widget _previewSections() {
    final rows = DashboardLayout.visibleOnly(_draft)
        .where((section) =>
            _visual.showQuickAccess || section['id'] != 'shortcuts')
        .toList();
    final wide = _previewDevice != 'phone';
    final cards = <Widget>[];
    final pending = <Map<String, dynamic>>[];
    final gap = _visual.density == 'compact' ? 5.0 : 9.0;
    void flush() {
      if (pending.isEmpty) return;
      if (pending.length == 2) {
        cards.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _previewCard(pending[0])),
          SizedBox(width: gap),
          Expanded(child: _previewCard(pending[1])),
        ]));
      } else {
        cards.add(_previewCard(pending.single));
      }
      pending.clear();
    }

    for (final row in rows) {
      if (wide && row['width'] == 'half') {
        pending.add(row);
        if (pending.length == 2) flush();
      } else {
        flush();
        cards.add(_previewCard(row));
      }
    }
    flush();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final card in cards)
        Padding(padding: EdgeInsets.only(bottom: gap), child: card)
    ]);
  }

  Widget _previewCard(Map<String, dynamic> row) {
    final id = row['id'] as String;
    final color = _visual.accent == 'violet'
        ? const Color(0xFF8052E7)
        : _visual.accent == 'emerald'
            ? const Color(0xFF0AB39C)
            : _blue;
    final icon = switch (id) {
      'summary' => Icons.school_outlined,
      'progress' => Icons.donut_large_outlined,
      'week' => Icons.emoji_events_outlined,
      'plan' => Icons.calendar_today_outlined,
      'recent' => Icons.history_rounded,
      'shortcuts' => Icons.bolt_rounded,
      'goals' => Icons.flag_outlined,
      'urgent' => Icons.priority_high_rounded,
      'resume' => Icons.play_circle_outline_rounded,
      _ => Icons.view_agenda_outlined,
    };
    return Container(
      constraints: BoxConstraints(
          minHeight: _visual.density == 'comfortable'
              ? 70
              : _visual.density == 'balanced'
                  ? 58
                  : 46),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: AcademyDesignMetrics.scaled(context, 12),
          border: Border.all(color: color.withValues(alpha: .23))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(icon, color: color, size: 19),
          const SizedBox(width: 8),
          if (_showPreviewLabels)
            Expanded(
                child: Text(DashboardLayout.labelOf(id),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700)))
          else
            const Spacer(),
          if (row['width'] == 'half')
            Icon(Icons.view_column_rounded, color: _cyan, size: 15),
        ]),
        if (_visual.showTrends &&
            {'progress', 'week', 'summary'}.contains(id)) ...[
          const SizedBox(height: 7),
          ClipRRect(
              borderRadius: AcademyDesignMetrics.scaled(context, 6),
              child: LinearProgressIndicator(
                  value: 0,
                  minHeight: 5,
                  color: color,
                  backgroundColor: const Color(0xFFDEECFC))),
        ],
        if (id == 'shortcuts' && _visual.showQuickAccess) ...[
          const SizedBox(height: 7),
          Row(children: [
            for (final symbol in [
              Icons.book_outlined,
              Icons.check_circle_outline,
              Icons.calendar_month_outlined
            ])
              Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: Icon(symbol, size: 17, color: color))
          ]),
        ],
      ]),
    );
  }

  Widget _footer(bool compact) => Container(
        decoration: const BoxDecoration(
            color: Color(0xFFD9EAFF),
            border: Border(top: BorderSide(color: Color(0xFFA2C7F1)))),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: HorizonFlow(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                  onPressed: _reset,
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: const Text('استعادة الافتراضي')),
              OutlinedButton.icon(
                  onPressed: _cancel,
                  icon: const Icon(Icons.close_rounded),
                  label: const Text('إلغاء التخصيص')),
              OutlinedButton.icon(
                  onPressed: _undo.isEmpty ? null : _undoChange,
                  icon: const Icon(Icons.undo_rounded),
                  label: const Text('تراجع')),
              OutlinedButton.icon(
                  onPressed: _redo.isEmpty ? null : _redoChange,
                  icon: const Icon(Icons.redo_rounded),
                  label: const Text('إعادة')),
              FilledButton.icon(
                  onPressed: _commit,
                  icon: const Icon(Icons.save_rounded),
                  label: const Text('حفظ التخصيص'),
                  style: FilledButton.styleFrom(
                      backgroundColor: _blue,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 22, vertical: 13))),
            ]),
      );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.icon, this.title, this.subtitle);
  final IconData icon;
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) => Row(children: [
        Icon(icon, color: const Color(0xFF075EE0)),
        const SizedBox(width: 9),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF0B3274))),
          Text(subtitle,
              style: const TextStyle(fontSize: 11, color: Color(0xFF42658C))),
        ])),
      ]);
}
