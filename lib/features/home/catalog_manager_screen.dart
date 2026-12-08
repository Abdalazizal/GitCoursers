import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'dart:convert';
import '../../app/widgets/academy_premium_menu.dart';
import '../../app/widgets/academy_select_field.dart';
import '../../app/widgets/academy_search_text.dart';
import '../../app/widgets/horizon_charts.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/catalog/catalog_visuals.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/catalog/section_style.dart';
import '../../core/catalog/section_repository.dart';
import '../../core/catalog/catalog_edit_history.dart';
import '../../core/storage/local_store.dart';

import '../../core/errors/academy_error_text.dart';

/// Admin design manager for all main and child sections. Catalog IDs never change.
/// All changes persist in the existing catalog backup collection.
class CatalogManagerScreen extends StatefulWidget {
  const CatalogManagerScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<CatalogManagerScreen> createState() => _CatalogManagerScreenState();
}

class _CatalogManagerScreenState extends State<CatalogManagerScreen> {
  late final repository = SectionRepository(widget.store);
  List<Map<String, dynamic>> sections = [];
  bool busy = true;
  String? error;
  String search = '';
  bool showHidden = true;
  bool saving = false;
  String? _baseline;
  late final history = CatalogEditHistory(widget.store);
  bool _historyAvailable(bool redo) {
    if (busy || saving) return false;
    try {
      return redo ? history.canRedo(_baseline) : history.canUndo(_baseline);
    } catch (_) {
      return false;
    }
  }

  bool get canUndo => _historyAvailable(false);
  bool get canRedo => _historyAvailable(true);
  bool _isCustom(Map<String, dynamic> item) =>
      item['id'].toString().startsWith('custom_');

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final records = await repository.load();
      final raw = widget.store.read(SectionRepository.key);
      if (raw != null && jsonEncode(jsonDecode(raw)) != jsonEncode(records)) {
        throw StateError('تغير الفهرس أثناء التحميل؛ أعد المحاولة');
      }
      if (mounted) {
        setState(() {
          sections = records;
          busy = false;
          error = null;
          _baseline = raw;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          error = describeError(e);
          busy = false;
        });
      }
    }
  }

  Future<void> _persist() async {
    if (saving || !mounted) return;
    final previous = _baseline;
    final snapshot =
        (jsonDecode(jsonEncode(sections)) as List).cast<Map<String, dynamic>>();
    for (var i = 0; i < snapshot.length; i++) {
      snapshot[i]['order'] = i;
      final children = (snapshot[i]['children'] as List).cast<Map>();
      for (var j = 0; j < children.length; j++) {
        children[j]['order'] = j;
      }
    }
    setState(() => saving = true);
    try {
      await history.save(snapshot, previous);
      if (mounted) {
        setState(() {
          sections = snapshot;
          error = null;
          _baseline = widget.store.read(SectionRepository.key);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('تعذر حفظ التعديلات: ${describeError(e)}')));
      }
      await _load();
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _moveHistory({required bool redo}) async {
    if (!_historyAvailable(redo)) return;
    setState(() => saving = true);
    try {
      await history.move(_baseline, redo: redo);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('تعذرت الاستعادة: ${describeError(e)}')));
      }
      await _load();
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _deleteCustom(
      Map<String, dynamic> item, Map<String, dynamic>? parent) async {
    if (!_isCustom(item) || saving) return;
    if (parent == null && (item['children'] as List).isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('أخفِ القسم أو انقل أقسامه الفرعية أولًا.')));
      return;
    }
    final confirm = await horizonShowDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
                title: const Text('إزالة القسم المخصص من الفهرس؟'),
                content: const Text(
                    'يُزال مدخل التنقل فقط؛ لا تُحذف بيانات المحتوى. يمكنك التراجع أو إعادة التطبيق من سجل التعديلات المحلي حتى بعد إعادة التشغيل.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: const Text('إزالة'))
                ]));
    if (confirm != true || !mounted || saving) return;
    final list = parent == null ? sections : parent['children'] as List;
    list.removeWhere((entry) => entry is Map && entry['id'] == item['id']);
    await _persist();
  }

  Future<void> _edit(Map<String, dynamic> item, {bool isChild = false}) async {
    final title = TextEditingController(text: item['title']?.toString() ?? '');
    final description =
        TextEditingController(text: item['description']?.toString() ?? '');
    final hex = TextEditingController(text: item['color']?.toString() ?? '');
    var icon = item['icon']?.toString() ?? 'folder';
    var kind = item['kind']?.toString() ?? 'note';
    try {
      final accepted = await horizonShowDialog<bool>(
          context: context,
          builder: (dialog) => DiscardChangesGuard(
              controllers: [title, description, hex],
              child: StatefulBuilder(
                  builder: (dialog, refresh) => AlertDialog(
                        title: const Text('هوية القسم ومعلوماته'),
                        content: SizedBox(
                            width: 480,
                            child: SingleChildScrollView(
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                  TextField(
                                      controller: title,
                                      maxLength: 90,
                                      decoration: const InputDecoration(
                                          labelText: 'اسم القسم')),
                                  TextField(
                                      controller: description,
                                      maxLength: 280,
                                      maxLines: 2,
                                      decoration: const InputDecoration(
                                          labelText: 'وصف القسم')),
                                  TextField(
                                      controller: hex,
                                      maxLength: 7,
                                      decoration: const InputDecoration(
                                          labelText: 'لون HEX (اختياري)',
                                          prefixText: '#')),
                                  Wrap(spacing: 6, runSpacing: 6, children: [
                                    for (final p
                                        in CatalogVisuals.presets.entries)
                                      ActionChip(
                                          label: Text(p.key),
                                          avatar: CircleAvatar(
                                              radius: 9,
                                              backgroundColor:
                                                  CatalogVisuals.color(
                                                      p.value)),
                                          onPressed: () =>
                                              refresh(() => hex.text = p.value))
                                  ]),
                                  if (isChild)
                                    AcademySelectField<String>(
                                        label: 'نوع النظام الفرعي',
                                        icon: Icons.account_tree_outlined,
                                        value: const [
                                          'resource',
                                          'assessment',
                                          'project',
                                          'lesson',
                                          'note',
                                          'enterprise_workflow'
                                        ].contains(kind)
                                            ? kind
                                            : 'note',
                                        options: const {
                                          'enterprise_workflow':
                                              'عقد مؤسسي مرتبط ببيانات محلية (ثابت)',
                                          'resource': 'مكتبة موارد ومراجع',
                                          'assessment': 'أسئلة وتقييمات',
                                          'project': 'مشاريع ومختبرات',
                                          'lesson': 'دروس ومحاضرات',
                                          'note': 'ملاحظات ومعرفة'
                                        },
                                        enabled: kind != 'enterprise_workflow',
                                        onChanged: (v) =>
                                            refresh(() => kind = v ?? 'note')),
                                  AcademySelectField<String>(
                                      label: 'الأيقونة المخصصة',
                                      icon: Icons.emoji_symbols_outlined,
                                      value:
                                          CatalogVisuals.icons.containsKey(icon)
                                              ? icon
                                              : 'folder',
                                      options: {
                                        for (final p
                                            in CatalogVisuals.icons.entries)
                                          p.key: p.key
                                      },
                                      onChanged: (value) => refresh(
                                          () => icon = value ?? 'folder')),
                                ]))),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(dialog, false),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () => Navigator.pop(dialog, true),
                              child: const Text('حفظ'))
                        ],
                      ))));
      if (accepted != true || !mounted) return;
      final color = hex.text.trim().replaceAll('#', '');
      if (title.text.trim().isEmpty ||
          (color.isNotEmpty && !RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(color))) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تحقق من اسم القسم ورمز HEX المكون من ست خانات')));
        return;
      }
      item['title'] = title.text.trim();
      item['description'] = description.text.trim();
      item['icon'] = icon;
      if (isChild) item['kind'] = kind;
      if (color.isEmpty) {
        item.remove('color');
      } else {
        item['color'] = color.toUpperCase();
      }
      await _persist();
    } finally {
      title.dispose();
      description.dispose();
      hex.dispose();
    }
  }

  Future<void> _style(Map<String, dynamic> item) async {
    final previous = SectionStyle.normalize(item);
    var layout = previous['layout'] as String;
    var density = previous['density'] as String;
    var cardStyle = previous['cardStyle'] as String;
    var headerStyle = previous['headerStyle'] as String;
    var columns = previous['columns'] as int;
    var corners = previous['cornerRadius'] as int;
    var iconSize = previous['iconSize'] as int;
    var padding = previous['cardPadding'] as int;
    var textScale = previous['textScale'] as double;
    final secondary = TextEditingController(
        text: previous['secondaryColor']?.toString() ?? '');
    try {
      final accepted = await horizonShowDialog<bool>(
          context: context,
          builder: (dialog) => DiscardChangesGuard(
              controllers: [secondary],
              child: StatefulBuilder(
                  builder: (dialog, refresh) => AlertDialog(
                        title: const Text('استوديو تصميم القسم'),
                        content: SizedBox(
                            width: 490,
                            child: SingleChildScrollView(
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                  const Text(
                                      'التصميم مستقل لكل قسم؛ ويمكن توحيد جميع الأقسام من لوحة الإدارة.'),
                                  const SizedBox(height: 10),
                                  _choice('نمط العرض', SectionStyle.layouts,
                                      layout, (v) => refresh(() => layout = v)),
                                  _choice(
                                      'الكثافة',
                                      SectionStyle.densities,
                                      density,
                                      (v) => refresh(() => density = v)),
                                  _choice(
                                      'شكل البطاقة',
                                      SectionStyle.cards,
                                      cardStyle,
                                      (v) => refresh(() => cardStyle = v)),
                                  _choice(
                                      'نوع الترويسة',
                                      SectionStyle.headers,
                                      headerStyle,
                                      (v) => refresh(() => headerStyle = v)),
                                  AcademySelectField<int>(
                                      label: 'عدد الأعمدة',
                                      icon: Icons.view_column_outlined,
                                      value: columns,
                                      options: {
                                        for (final n in SectionStyle.columns)
                                          n: n == 0
                                              ? 'تلقائي متجاوب'
                                              : '$n أعمدة'
                                      },
                                      onChanged: (v) {
                                        if (v != null) {
                                          refresh(() => columns = v);
                                        }
                                      }),
                                  AcademySelectField<int>(
                                      label: 'استدارة زوايا البطاقات',
                                      icon: Icons.rounded_corner,
                                      value: corners,
                                      options: {
                                        for (final n in SectionStyle.corners)
                                          n: '$n px'
                                      },
                                      onChanged: (v) {
                                        if (v != null) {
                                          refresh(() => corners = v);
                                        }
                                      }),
                                  AcademySelectField<int>(
                                      label: 'حجم أيقونات البطاقات',
                                      icon: Icons.widgets_outlined,
                                      value: iconSize,
                                      options: {
                                        for (final n in SectionStyle.iconSizes)
                                          n: '$n px'
                                      },
                                      onChanged: (v) {
                                        if (v != null) {
                                          refresh(() => iconSize = v);
                                        }
                                      }),
                                  AcademySelectField<int>(
                                      label: 'الحشوة الداخلية للبطاقات',
                                      icon: Icons.space_bar_rounded,
                                      value: padding,
                                      options: {
                                        for (final n in SectionStyle.paddings)
                                          n: '$n px'
                                      },
                                      onChanged: (v) {
                                        if (v != null) {
                                          refresh(() => padding = v);
                                        }
                                      }),
                                  AcademySelectField<double>(
                                      label: 'حجم الخط في البطاقات',
                                      icon: Icons.format_size,
                                      value: textScale,
                                      options: {
                                        for (final n in SectionStyle.textScales)
                                          n: '${(n * 100).round()}%'
                                      },
                                      onChanged: (v) {
                                        if (v != null) {
                                          refresh(() => textScale = v);
                                        }
                                      }),
                                  TextField(
                                      controller: secondary,
                                      maxLength: 7,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'اللون الثانوي HEX (اختياري)',
                                          prefixText: '#')),
                                  const SizedBox(height: 6),
                                  Container(
                                      height: 54,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                          borderRadius:
                                              AcademyDesignMetrics.scaled(
                                                  context, 16),
                                          gradient: LinearGradient(colors: [
                                            CatalogVisuals.color(
                                                    item['color']) ??
                                                Theme.of(dialog)
                                                    .colorScheme
                                                    .primary,
                                            CatalogVisuals.color(
                                                    secondary.text) ??
                                                Theme.of(dialog)
                                                    .colorScheme
                                                    .tertiary
                                          ])),
                                      child: const Text('معاينة هوية القسم',
                                          style: TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold))),
                                ]))),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(dialog, false),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () => Navigator.pop(dialog, true),
                              child: const Text('اعتماد التصميم'))
                        ],
                      ))));
      if (accepted != true || !mounted) return;
      if (secondary.text.trim().isNotEmpty &&
          SectionStyle.color(secondary.text) == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('اللون الثانوي يجب أن يتكون من ست خانات HEX')));
        return;
      }
      item.addAll(SectionStyle.normalize({
        'layout': layout,
        'density': density,
        'cardStyle': cardStyle,
        'headerStyle': headerStyle,
        'columns': columns,
        'cornerRadius': corners,
        'iconSize': iconSize,
        'cardPadding': padding,
        'textScale': textScale,
        'secondaryColor': secondary.text,
      }));
      if (secondary.text.trim().isEmpty) item.remove('secondaryColor');
      await _persist();
    } finally {
      secondary.dispose();
    }
  }

  Widget _choice(String title, List<String> values, String chosen,
          ValueChanged<String> change) =>
      Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final value in values)
                ChoiceChip(
                    label: Text(SectionStyle.label(value)),
                    selected: chosen == value,
                    onSelected: (_) => change(value)),
            ]),
          ]));

  Future<void> _unify() async {
    if (sections.isEmpty) return;
    final source = sections.first;
    final selected = await horizonShowDialog<String>(
        context: context,
        builder: (dialog) => SimpleDialog(
                title: const Text('اختر القسم المرجعي للتصميم الموحد'),
                children: [
                  for (final section in sections)
                    SimpleDialogOption(
                        onPressed: () =>
                            Navigator.pop(dialog, section['id'].toString()),
                        child: Text(section['title'].toString()))
                ]));
    if (selected == null || !mounted) return;
    final reference =
        sections.firstWhere((s) => s['id'] == selected, orElse: () => source);
    final confirmed = await horizonShowDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
                title: const Text('توحيد التصاميم؟'),
                content: const Text(
                    'سيُنسخ تخطيط القسم المختار وكثافته وشكل بطاقاته إلى كل الأقسام الرئيسية والفرعية. تبقى الأسماء والأيقونات والألوان والمحتويات دون تغيير.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: const Text('توحيد'))
                ]));
    if (confirmed != true || !mounted) return;
    final style = SectionStyle.normalize(reference);
    for (final section in sections) {
      section.addAll(style);
      for (final raw in section['children'] as List) {
        if (raw is Map<String, dynamic>) raw.addAll(style);
      }
    }
    await _persist();
  }

  Future<void> _add({Map<String, dynamic>? parent}) async {
    final title = TextEditingController();
    try {
      final accepted = await horizonShowDialog<bool>(
          context: context,
          builder: (dialog) => DiscardChangesGuard(
              controllers: [title],
              child: AlertDialog(
                  title:
                      Text(parent == null ? 'قسم رئيسي جديد' : 'قسم فرعي جديد'),
                  content: TextField(
                      controller: title,
                      autofocus: true,
                      maxLength: 90,
                      decoration:
                          const InputDecoration(labelText: 'اسم القسم')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialog, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(dialog, true),
                        child: const Text('إضافة'))
                  ])));
      if (accepted != true || title.text.trim().isEmpty || !mounted) return;
      final id = 'custom_${DateTime.now().microsecondsSinceEpoch}';
      if (parent == null) {
        sections.add({
          'id': id,
          'title': title.text.trim(),
          'description': '',
          'icon': 'folder',
          'enabled': true,
          'children': <Map<String, dynamic>>[]
        });
      } else {
        final children = parent['children'] as List;
        children.add({
          'id': id,
          'title': title.text.trim(),
          'icon': 'folder',
          'enabled': true
        });
      }
      await _persist();
    } finally {
      title.dispose();
    }
  }

  Widget _entry(Map<String, dynamic> item,
      {Map<String, dynamic>? parent, int? index}) {
    final tint = CatalogVisuals.color(item['color']) ??
        Theme.of(context).colorScheme.primary;
    return HorizonListRow(
        leading: CircleAvatar(
            backgroundColor: tint.withValues(alpha: .13),
            child: Icon(
                CatalogVisuals.forEntry(item,
                    parentId: parent?['id']?.toString()),
                color: tint,
                size: 20)),
        title: Text(item['title'].toString(), maxLines: 2),
        subtitle: Text(
            '${item['description']?.toString().isNotEmpty == true ? item['description'] : 'هوية بصرية قابلة للتخصيص'} · ${SectionStyle.label(SectionStyle.select(item['density'], SectionStyle.densities, 'balanced'))}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis),
        trailing: PopupMenuButton<String>(
            constraints: const BoxConstraints(
                minWidth: 210, maxWidth: 350, maxHeight: 430),
            position: PopupMenuPosition.under,
            tooltip: 'إدارة القسم',
            onSelected: (action) async {
              switch (action) {
                case 'edit':
                  await _edit(item, isChild: parent != null);
                  break;
                case 'style':
                  await _style(item);
                  break;
                case 'delete':
                  await _deleteCustom(item, parent);
                  break;
                case 'toggle':
                  item['enabled'] = item['enabled'] == false;
                  await _persist();
                  break;
                case 'up':
                  if (parent != null && index != null && index > 0) {
                    final children = parent['children'] as List;
                    children.insert(index - 1, children.removeAt(index));
                    await _persist();
                  }
                  break;
                case 'down':
                  if (parent != null && index != null) {
                    final children = parent['children'] as List;
                    if (index < children.length - 1) {
                      children.insert(index + 1, children.removeAt(index));
                      await _persist();
                    }
                  }
                  break;
              }
            },
            itemBuilder: (_) => [
                  AcademyPremiumMenu.action<String>(
                      'edit',
                      'الاسم · الوصف · اللون · الأيقونة',
                      Icons.edit_note_rounded),
                  AcademyPremiumMenu.action<String>(
                      'style',
                      'التخطيط · الكثافة · البطاقات · الترويسة',
                      Icons.tune_rounded),
                  AcademyPremiumMenu.action<String>(
                      'toggle',
                      item['enabled'] == false
                          ? 'استعادة القسم'
                          : 'أرشفة / إخفاء القسم',
                      item['enabled'] == false
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined),
                  if (_isCustom(item))
                    AcademyPremiumMenu.action<String>('delete',
                        'إزالة من الفهرس', Icons.delete_outline_rounded),
                  if (parent != null && index != null && index > 0)
                    AcademyPremiumMenu.action<String>(
                        'up', 'تحريك للأعلى', Icons.tune_rounded),
                  if (parent != null &&
                      index != null &&
                      index < (parent['children'] as List).length - 1)
                    AcademyPremiumMenu.action<String>(
                        'down', 'تحريك للأسفل', Icons.tune_rounded),
                ]),
        enabled: true);
  }

  Widget _section(Map<String, dynamic> section) {
    final children = (section['children'] as List).whereType<Map>().toList();
    final shown = children
        .where((c) =>
            (showHidden || c['enabled'] != false) &&
            (search.trim().isEmpty ||
                c['title']
                    .toString()
                    .toLowerCase()
                    .contains(search.trim().toLowerCase()) ||
                section['title']
                    .toString()
                    .toLowerCase()
                    .contains(search.trim().toLowerCase())))
        .toList();
    final tint = CatalogVisuals.color(section['color']) ??
        Theme.of(context).colorScheme.primary;
    return HorizonPanel(
        padding: EdgeInsets.zero,
        key: ValueKey(section['id']),
        margin: const EdgeInsets.only(bottom: 10),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          leading: Icon(CatalogVisuals.forEntry(section), color: tint),
          title: Text(section['title'].toString(),
              style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text(
              '${children.length} قسم فرعي · ${section['enabled'] == false ? 'مخفي' : 'ظاهر'}'),
          children: [
            _entry(section),
            Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: OutlinedButton.icon(
                        onPressed: () => _add(parent: section),
                        icon: const Icon(Icons.add),
                        label: const Text('إضافة قسم فرعي')))),
            for (final child in shown)
              _entry(
                  child is Map<String, dynamic>
                      ? child
                      : Map<String, dynamic>.from(child),
                  parent: section,
                  index: children.indexWhere((c) => c['id'] == child['id'])),
          ],
        ));
  }

  void _overview() {
    final children =
        sections.expand((s) => (s['children'] as List).whereType<Map>());
    final visible = sections.where((s) => s['enabled'] != false).length;
    final visibleChildren = sections
        .where((s) => s['enabled'] != false)
        .expand((s) => (s['children'] as List).whereType<Map>())
        .where((c) => c['enabled'] != false)
        .length;
    horizonShowDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
                title: const Text('مؤشرات فهرس الأقسام'),
                content: SizedBox(
                    width: 480,
                    child: SingleChildScrollView(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text(
                          'أعداد حقيقية من الفهرس المحلي، وليست إحصاءات الطلاب أو الاستخدام.'),
                      const SizedBox(height: 12),
                      HorizonBarChart(items: [
                        HorizonBarItem(label: 'رئيسية ظاهرة', value: visible),
                        HorizonBarItem(
                            label: 'رئيسية مخفية',
                            value: sections.length - visible),
                        HorizonBarItem(
                            label: 'فرعية ظاهرة', value: visibleChildren),
                        HorizonBarItem(
                            label: 'فرعية غير ظاهرة',
                            value: children.length - visibleChildren),
                      ]),
                    ]))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog),
                      child: const Text('إغلاق'))
                ]));
  }

  @override
  Widget build(BuildContext context) {
    final q = AcademySearchText.normalize(search);
    final filtered = sections.where((s) {
      if (!showHidden && s['enabled'] == false) return false;
      if (q.isEmpty) return true;
      return AcademySearchText.matches(
              AcademySearchText.normalize(s['title'].toString()), q) ||
          (s['children'] as List).whereType<Map>().any((c) =>
              AcademySearchText.matches(
                  AcademySearchText.normalize(c['title'].toString()), q));
    }).toList();
    return Scaffold(
        appBar: AcademyAppBar(
            title: const Text('مركز إدارة الأقسام والتصميم'),
            actions: [
              IconButton(
                  tooltip: 'تحديث الأقسام',
                  onPressed: saving || busy ? null : _load,
                  icon: const Icon(Icons.refresh_rounded)),
              IconButton(
                  tooltip: 'تراجع عن آخر تعديل',
                  onPressed: canUndo ? () => _moveHistory(redo: false) : null,
                  icon: const Icon(Icons.undo_rounded)),
              IconButton(
                  tooltip: 'إعادة التطبيق',
                  onPressed: canRedo ? () => _moveHistory(redo: true) : null,
                  icon: const Icon(Icons.redo_rounded)),
            ]),
        body: busy
            ? const Center(child: CircularProgressIndicator())
            : error != null
                ? Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(error!),
                    TextButton(
                        onPressed: _load, child: const Text('إعادة المحاولة'))
                  ]))
                : AbsorbPointer(
                    absorbing: saving,
                    child: Column(children: [
                      if (saving) const LinearProgressIndicator(),
                      Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(children: [
                            TextField(
                                inputFormatters: [
                                  LengthLimitingTextInputFormatter(
                                      TextLimits.short)
                                ],
                                decoration: const InputDecoration(
                                    prefixIcon: Icon(Icons.search),
                                    labelText:
                                        'ابحث في كل الأقسام الرئيسية والفرعية',
                                    isDense: true),
                                onChanged: (v) => setState(() => search = v)),
                            const SizedBox(height: 8),
                            Wrap(spacing: 8, runSpacing: 6, children: [
                              ActionChip(
                                  avatar: const Icon(Icons.bar_chart_rounded,
                                      size: 18),
                                  label: Text(
                                      '${sections.length} قسمًا رئيسيًا · المؤشرات'),
                                  onPressed: _overview),
                              Chip(
                                  avatar: const Icon(
                                      Icons.visibility_off_outlined,
                                      size: 18),
                                  label: Text(
                                      '${sections.where((s) => s["enabled"] == false).length} مخفي')),
                              FilterChip(
                                  label: const Text('الأقسام المخفية'),
                                  selected: showHidden,
                                  onSelected: (v) =>
                                      setState(() => showHidden = v)),
                              OutlinedButton.icon(
                                  onPressed: _unify,
                                  icon: const Icon(Icons.layers_outlined),
                                  label: const Text('توحيد التخطيطات')),
                              FilledButton.tonalIcon(
                                  onPressed: () => _add(),
                                  icon: const Icon(Icons.add),
                                  label: const Text('قسم رئيسي')),
                            ]),
                            const Text(
                                'تغيير الهوية أو التخطيط لا يحذف البيانات. لإعادة الترتيب اسحب الأقسام الرئيسية عند إلغاء البحث.'),
                          ])),
                      Expanded(
                          child: filtered.isEmpty
                              ? const Center(
                                  child:
                                      HorizonInlineEmpty('لا توجد نتائج بحث'))
                              : q.isNotEmpty || !showHidden
                                  ? HorizonListView.builder(
                                      padding: const EdgeInsets.all(12),
                                      itemCount: filtered.length,
                                      itemBuilder: (_, i) =>
                                          _section(filtered[i]))
                                  : HorizonReorderableListView.builder(
                                      padding: const EdgeInsets.all(12),
                                      itemCount: sections.length,
                                      onReorder: (oldIndex, newIndex) async {
                                        if (newIndex > oldIndex) newIndex--;
                                        setState(() => sections.insert(newIndex,
                                            sections.removeAt(oldIndex)));
                                        await _persist();
                                      },
                                      itemBuilder: (_, i) =>
                                          _section(sections[i]))),
                    ])));
  }
}
