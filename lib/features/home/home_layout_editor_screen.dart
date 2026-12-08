import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/text_limits.dart';
import '../../core/cloud/studio_remote_media.dart';
import '../../core/home/studio_media_library.dart';
import 'dart:typed_data';
import '../../core/cloud/studio_encrypted_design_backup.dart';
import '../../core/home/studio_component_canvas.dart';
import 'widgets/studio_component_canvas_view.dart';
import '../../core/home/home_dynamic_cards.dart';
import '../../core/home/studio_free_canvas.dart';
import '../../core/home/studio_card_media.dart';
import '../../core/home/studio_appearance_engine.dart';
import '../../core/home/studio_design_diagnostics.dart';
import 'widgets/studio_free_canvas_board.dart';
import 'package:file_picker/file_picker.dart';
import '../../core/home/studio_revision_log.dart';
import '../../core/home/studio_design_versions.dart';
import '../../core/home/studio_template_collections.dart';
import '../../core/home/studio_component_transfer.dart';
import '../../core/home/studio_canvas_organizer.dart';
import '../../core/home/studio_component_layout.dart';
import '../../core/home/studio_design_transfer.dart';
import '../../core/home/studio_design_sync.dart';
import '../../core/home/studio_bulk_policy.dart';
import 'widgets/studio_requirements_panel.dart';
import 'dart:convert';
import 'package:flutter/services.dart';
import '../../core/home/home_card_palette.dart';
import '../../app/widgets/academy_premium_menu.dart';
import '../../app/widgets/academy_select_field.dart';
import '../../core/catalog/catalog_visuals.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/material.dart';
import '../../core/home/home_hub.dart';
import '../../core/home/home_layout.dart';
import '../../core/home/home_layout_service.dart';
import '../../core/storage/local_store.dart';

import '../../core/errors/academy_error_text.dart';

/// Page designer for the first main section. Changes stay local and are backed
/// up with the existing home settings collection.
class HomeLayoutEditorScreen extends StatefulWidget {
  const HomeLayoutEditorScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<HomeLayoutEditorScreen> createState() => _HomeLayoutEditorScreenState();
}

class _HomeLayoutEditorScreenState extends State<HomeLayoutEditorScreen> {
  late Map<String, dynamic> prefs;
  bool busy = false;
  String? _expectedRaw;
  String? error;
  final List<Map<String, dynamic>> undoHistory = [];
  final List<Map<String, dynamic>> redoHistory = [];
  double columnsDraft = 0;
  double gapDraft = 12;
  String previewDevice = 'phone';
  bool previewAll = false;
  String dynamicQuery = '';
  String dynamicFilter = 'all';
  String dynamicGroup = 'all';
  String dynamicOrderDevice = 'phone';
  List<Map<String, dynamic>>? _componentClipboard;
  final Map<String, double> _resizeDraft = {};
  final Map<String, double> _resizeDx = {};
  List<StudioRemoteMediaItem>? _remoteMedia;
  bool _remoteLoading = false;
  @override
  void initState() {
    super.initState();
    try {
      _expectedRaw = widget.store.read(HomeHub.settingsKey);
      final stored = widget.store.readRecords(HomeHub.settingsKey);
      if (stored.length > 1 ||
          stored.any((r) => r['id'] != 'home_preferences')) {
        throw const FormatException('invalid home prefs');
      }
      prefs = HomeHub.normalizeSettings(stored.isEmpty ? null : stored.first);
    } catch (_) {
      error = 'لا يمكن قراءة تخصيص الرئيسية. لن تُستبدل البيانات غير الصالحة.';
      prefs = HomeHub.normalizeSettings(null);
    }
    columnsDraft = (prefs['layoutColumns'] as int).toDouble();
    gapDraft = (prefs['layoutGap'] as num).toDouble();
  }

  Future<bool> _save(Map<String, dynamic> next,
      {bool track = true, String? expectedAccount}) async {
    if (error != null ||
        busy ||
        (expectedAccount != null &&
            widget.store.activeAccount != expectedAccount)) {
      return false;
    }
    if (!StudioCardMedia.withinBudget(next['dynamicCards'])) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'تجاوز إجمالي الصور 2 ميجابايت أو الحد المسموح لكل بطاقة.')));
      }
      return false;
    }
    setState(() => busy = true);
    try {
      // Persist a bounded metadata-only local trail, not private card content.
      final cardsChanged =
          jsonEncode(next['dynamicCards']) != jsonEncode(prefs['dynamicCards']);
      final layoutChanged =
          jsonEncode(next['layoutCards']) != jsonEncode(prefs['layoutCards']);
      final canvasChanged = jsonEncode(next['studioCanvasLayouts']) !=
          jsonEncode(prefs['studioCanvasLayouts']);
      final category =
          (cardsChanged && layoutChanged) || (canvasChanged && cardsChanged)
              ? 'mixed'
              : canvasChanged
                  ? 'canvas'
                  : cardsChanged
                      ? 'cards'
                      : layoutChanged
                          ? 'layout'
                          : 'appearance';
      final audited = {
        ...next,
        'studioRevisions': StudioRevisionLog.append(prefs['studioRevisions'],
            timestamp: DateTime.now(), category: category, replay: !track)
      };
      final valid = await HomeLayoutService(widget.store,
              expectedAccount: expectedAccount)
          .save(audited, expectedRaw: _expectedRaw);
      _expectedRaw = widget.store.read(HomeHub.settingsKey);
      if (mounted) {
        setState(() {
          if (track) {
            undoHistory.add(HomeHub.normalizeSettings(prefs));
            if (undoHistory.length > 20) undoHistory.removeAt(0);
            redoHistory.clear();
          }
          prefs = valid;
          columnsDraft = (valid['layoutColumns'] as int).toDouble();
          gapDraft = (valid['layoutGap'] as num).toDouble();
        });
      }
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'تعذر حفظ التخطيط: ${describeError(e)}. لم تفقد بيانات التصميم السابق؛ أعد فتح المصمم عند التعارض.')));
      }
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _exportDesign() async {
    try {
      final payload = StudioDesignTransfer.encode(prefs);
      await Clipboard.setData(ClipboardData(text: payload));
      _studioMessage('تم نسخ حزمة تصميم V2 مع فحص سلامة النقل إلى الحافظة.');
    } catch (e) {
      _studioMessage('تعذر تصدير التصميم: ${describeError(e)}');
    }
  }

  Future<void> _importDesign() async {
    if (busy || error != null) return;
    final controller = TextEditingController();
    try {
      final clipboard = await Clipboard.getData('text/plain');
      controller.text = clipboard?.text ?? '';
      if (!mounted) return;
      final accepted = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [controller],
              child: AlertDialog(
                  title: const Text('استيراد تصميم متحقق منه'),
                  content: SizedBox(
                      width: 440,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text(
                            'يدعم النسخ القديمة V1 والجديدة V2. الاستيراد يقتصر على بيانات التصميم ولا يستبدل مهامك أو نتائجك.'),
                        const SizedBox(height: 12),
                        TextField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.bulk)
                            ],
                            controller: controller,
                            minLines: 3,
                            maxLines: 6,
                            decoration: const InputDecoration(
                                border: OutlineInputBorder(),
                                labelText: 'محتويات نسخة التصميم JSON')),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('فحص ومراجعة'))
                  ])));
      if (accepted != true || !mounted) return;
      final incoming = StudioDesignTransfer.decode(controller.text);
      final diff = StudioDesignTransfer.preview(prefs, incoming);
      if (!mounted) return;
      final mode = await horizonShowDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('مراجعة الاستيراد الآمن'),
                  content: SizedBox(
                      width: 430,
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                                'حقول التصميم التي تختلف: ${diff['changedSettings']}'),
                            Text(
                                'بطاقات النسخة: ${diff['incomingCards']} • بطاقاتك الحالية: ${diff['currentCards']}'),
                            Text('الصور في النسخة: ${diff['incomingImages']}'),
                            Text(
                                'بطاقاتك المقفلة المحفوظة في وضع الإضافة: ${diff['lockedCardsPreservedByAppend']}'),
                            const SizedBox(height: 10),
                            const Text(
                                'الاستبدال يعيد إعدادات التصميم الموجودة في النسخة. الإضافة تنسخ بطاقات جديدة فقط دون استبدال بطاقاتك أو تصميمك الحالي.'),
                          ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    if (incoming['dynamicCards'] is List)
                      OutlinedButton(
                          onPressed: () => Navigator.pop(ctx, 'append'),
                          child: const Text('إضافة البطاقات فقط')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, 'replace'),
                        child: const Text('استبدال إعدادات التصميم')),
                  ]));
      if (mode == null || !mounted) return;
      final next = StudioDesignTransfer.apply(prefs, incoming, mode: mode);
      await _save(next);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'لم يتم الاستيراد؛ بقي التصميم محفوظًا: ${describeError(e)}')));
      }
    } finally {
      controller.dispose();
    }
  }

  Future<void> _undo() async {
    if (undoHistory.isEmpty || busy) return;
    final previous = undoHistory.last;
    final present = HomeHub.normalizeSettings(prefs);
    if (await _save(previous, track: false) && mounted) {
      setState(() {
        undoHistory.removeLast();
        redoHistory.add(present);
      });
    }
  }

  Future<void> _redo() async {
    if (redoHistory.isEmpty || busy) return;
    final next = redoHistory.last;
    final present = HomeHub.normalizeSettings(prefs);
    if (await _save(next, track: false) && mounted) {
      setState(() {
        redoHistory.removeLast();
        undoHistory.add(present);
      });
    }
  }

  Future<void> _color(String id) async {
    final raw = (prefs['cardColors'] as Map)[id]?.toString();
    final initial = HomeCardPalette.customColor(raw) ??
        Theme.of(context).colorScheme.primary;
    var gradient =
        ((prefs['cardGradients'] as Map?)?[id] as num?)?.toDouble() ?? 0;
    var shadow = ((prefs['cardShadows'] as Map?)?[id] as num?)?.toDouble() ?? 0;
    var angle =
        ((prefs['cardGradientAngles'] as Map?)?[id] as num?)?.toDouble() ?? 135;
    var opacity =
        ((prefs['cardOpacity'] as Map?)?[id] as num?)?.toDouble() ?? 1;
    var selectedChannel = 'background';
    final channelKeys = <String, String>{
      'background': 'cardColors',
      'text': 'cardTextColors',
      'icon': 'cardIconColors',
      'border': 'cardBorderColors',
      'end': 'cardGradientEnds'
    };
    final channels = <String, HSVColor>{
      for (final e in channelKeys.entries)
        e.key: HSVColor.fromColor(
            HomeCardPalette.customColor((prefs[e.value] as Map?)?[id]) ??
                initial)
    };

    final accepted = await horizonShowDialog<bool>(
        context: context,
        builder: (dialog) => StatefulBuilder(builder: (dialog, update) {
              final color = channels[selectedChannel]!.toColor();
              Widget channel(String title, double value, double max,
                      ValueChanged<double> onChange) =>
                  Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('$title: ${value.round()}'),
                        Slider(
                            value: value.clamp(0, max),
                            min: 0,
                            max: max,
                            onChanged: (v) => update(() => onChange(v))),
                      ]);
              return AlertDialog(
                  title: Text('استوديو ألوان ${HomeLayout.labels[id]}'),
                  content: SizedBox(
                      width: 440,
                      child: SingleChildScrollView(
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text(
                            'تحكم بصري في درجة اللون والتشبع والإضاءة؛ لا تحتاج إلى كتابة رموز.'),
                        const SizedBox(height: 10),
                        Container(
                            height: 76,
                            decoration: BoxDecoration(
                                color: color,
                                borderRadius:
                                    AcademyDesignMetrics.scaled(context, 16),
                                gradient: HomeCardPalette.advancedGradient(
                                    start: color,
                                    end: channels['end']!.toColor(),
                                    intensity: gradient,
                                    degrees: angle),
                                boxShadow: HomeCardPalette.shadows(
                                    tint: color, intensity: shadow))),
                        const SizedBox(height: 18),
                        Wrap(spacing: 5, runSpacing: 5, children: [
                          for (final e in const {
                            'background': 'الخلفية',
                            'text': 'النص',
                            'icon': 'الأيقونة',
                            'border': 'الحدود',
                            'end': 'نهاية التدرج'
                          }.entries)
                            ChoiceChip(
                                label: Text(e.value),
                                selected: selectedChannel == e.key,
                                onSelected: (_) =>
                                    update(() => selectedChannel = e.key)),
                        ]),
                        channel(
                            'درجة اللون',
                            channels[selectedChannel]!.hue,
                            360,
                            (v) => channels[selectedChannel] =
                                channels[selectedChannel]!.withHue(v)),
                        channel(
                            'التشبع',
                            channels[selectedChannel]!.saturation * 100,
                            100,
                            (v) => channels[selectedChannel] =
                                channels[selectedChannel]!
                                    .withSaturation(v / 100)),
                        channel(
                            'الإضاءة / التفتيح والتغميق',
                            channels[selectedChannel]!.value * 100,
                            100,
                            (v) => channels[selectedChannel] =
                                channels[selectedChannel]!.withValue(v / 100)),
                        channel('قوة التدرج', gradient * 100, 100,
                            (v) => gradient = v / 100),
                        channel('قوة الظل', shadow * 100, 100,
                            (v) => shadow = v / 100),
                        channel('زاوية التدرج', angle, 360, (v) => angle = v),
                        channel('شفافية الخلفية', opacity * 100, 100,
                            (v) => opacity = (v / 100).clamp(.2, 1)),
                        Text(
                            'تباين النص مع اللون المحدد: ${HomeCardPalette.contrast(channels['text']!.toColor(), channels['background']!.toColor()).toStringAsFixed(1)}:1'),
                        if (HomeCardPalette.contrast(
                                channels['text']!.toColor(),
                                channels['background']!.toColor()) <
                            4.5)
                          const Text(
                              'تنبيه: التباين أقل من 4.5:1، وقد يصعب قراءة النص.'),
                        const SizedBox(height: 8),
                        Wrap(spacing: 7, runSpacing: 7, children: [
                          for (final preset in HomeCardPalette.presets.entries)
                            Tooltip(
                                message: preset.key,
                                child: InkWell(
                                    onTap: () => update(() =>
                                        channels[selectedChannel] =
                                            HSVColor.fromColor(
                                                HomeCardPalette.customColor(
                                                    preset.value)!)),
                                    child: CircleAvatar(
                                        radius: 17,
                                        backgroundColor:
                                            HomeCardPalette.customColor(
                                                preset.value)))),
                        ]),
                      ]))),
                  actions: [
                    TextButton(
                        onPressed: () {
                          update(() {
                            channels['background'] = HSVColor.fromColor(
                                Theme.of(context).colorScheme.primary);
                            gradient = 0;
                            shadow = 0;
                          });
                          Navigator.pop(dialog, false);
                        },
                        child: const Text('استعادة الافتراضي')),
                    TextButton(
                        onPressed: () => Navigator.pop(dialog),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(dialog, true),
                        child: const Text('تطبيق'))
                  ]);
            }));
    if (accepted == null || !mounted) return;
    final colors = Map<String, dynamic>.from(prefs['cardColors'] as Map);
    final gradients = Map<String, dynamic>.from(prefs['cardGradients'] as Map);
    final shadows = Map<String, dynamic>.from(prefs['cardShadows'] as Map);
    if (!accepted) {
      colors.remove(id);
      gradients.remove(id);
      shadows.remove(id);
    } else {
      final c = channels['background']!.toColor();
      colors[id] = HomeCardPalette.hex(c);
      gradients[id] = gradient;
      shadows[id] = shadow;
    }
    final extras = <String, dynamic>{};
    for (final entry in channelKeys.entries) {
      if (entry.key == 'background') continue;
      final next = Map<String, dynamic>.from(prefs[entry.value] as Map? ?? {});
      if (accepted) {
        next[id] = HomeCardPalette.hex(channels[entry.key]!.toColor());
      } else {
        next.remove(id);
      }
      extras[entry.value] = next;
    }
    final angles =
        Map<String, dynamic>.from(prefs['cardGradientAngles'] as Map? ?? {});
    final opacities =
        Map<String, dynamic>.from(prefs['cardOpacity'] as Map? ?? {});
    if (accepted) {
      angles[id] = angle;
      opacities[id] = opacity;
    } else {
      angles.remove(id);
      opacities.remove(id);
    }
    await _save({
      ...prefs,
      ...extras,
      'cardColors': colors,
      'cardGradients': gradients,
      'cardShadows': shadows,
      'cardGradientAngles': angles,
      'cardOpacity': opacities
    });
  }

  Future<void> _visibility(String id) async {
    final existing = (prefs['cardVisibilityRules'] as Map?)?[id];
    final rule = existing is Map ? existing : const <String, dynamic>{};
    var enabled = rule['enabled'] == true;
    DateTime? fromDate = rule['fromDate'] is String
        ? DateTime.tryParse(rule['fromDate'] as String)
        : null;
    DateTime? untilDate = rule['untilDate'] is String
        ? DateTime.tryParse(rule['untilDate'] as String)
        : null;
    var start = (rule['startMinute'] as int?) ?? 480;
    var end = (rule['endMinute'] as int?) ?? 1260;
    final selected = <int>{
      ...(rule['weekdays'] is List
          ? (rule['weekdays'] as List).whereType<int>()
          : <int>[1, 2, 3, 4, 5, 6, 7])
    };
    final accepted = await horizonShowDialog<bool>(
        context: context,
        builder: (dialog) => StatefulBuilder(
            builder: (dialog, update) => AlertDialog(
                  title: Text('جدولة ظهور ${HomeLayout.labels[id]}'),
                  content: SizedBox(
                      width: 420,
                      child: SingleChildScrollView(
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                        SwitchListTile(
                            title: const Text('تفعيل قواعد الظهور'),
                            value: enabled,
                            onChanged: (v) => update(() => enabled = v)),
                        const Text(
                            'تظهر البطاقة فقط في الأيام والفترة المختارة. تدعم الفترة الممتدة بعد منتصف الليل.'),
                        OutlinedButton(
                            onPressed: () async {
                              final d = await showDatePicker(
                                  context: dialog,
                                  initialDate: fromDate ?? DateTime.now(),
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2100));
                              if (d != null) update(() => fromDate = d);
                            },
                            child: Text(fromDate == null
                                ? 'بداية تاريخية: بلا قيد'
                                : 'من تاريخ: ${fromDate!.year}-${fromDate!.month}-${fromDate!.day}')),
                        OutlinedButton(
                            onPressed: () async {
                              final d = await showDatePicker(
                                  context: dialog,
                                  initialDate:
                                      untilDate ?? fromDate ?? DateTime.now(),
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2100));
                              if (d != null) update(() => untilDate = d);
                            },
                            child: Text(untilDate == null
                                ? 'نهاية تاريخية: بلا قيد'
                                : 'إلى تاريخ: ${untilDate!.year}-${untilDate!.month}-${untilDate!.day}')),
                        TextButton(
                            onPressed: () => update(() {
                                  fromDate = null;
                                  untilDate = null;
                                }),
                            child: const Text('إزالة حدود التاريخ')),
                        Wrap(spacing: 4, children: [
                          for (var day = 1; day <= 7; day++)
                            FilterChip(
                                label: Text(const [
                                  'إث',
                                  'ثل',
                                  'أر',
                                  'خم',
                                  'جم',
                                  'سب',
                                  'أح'
                                ][day - 1]),
                                selected: selected.contains(day),
                                onSelected: (value) => update(() {
                                      if (value) {
                                        selected.add(day);
                                      } else {
                                        selected.remove(day);
                                      }
                                    }))
                        ]),
                        Text(
                            'بداية الظهور: ${TimeOfDay(hour: start ~/ 60, minute: start % 60).format(dialog)}'),
                        OutlinedButton(
                            onPressed: () async {
                              final time = await showTimePicker(
                                  context: dialog,
                                  initialTime: TimeOfDay(
                                      hour: start ~/ 60, minute: start % 60));
                              if (time != null) {
                                update(
                                    () => start = time.hour * 60 + time.minute);
                              }
                            },
                            child: const Text('اختيار وقت البداية')),
                        Text(
                            'نهاية الظهور: ${TimeOfDay(hour: end ~/ 60, minute: end % 60).format(dialog)}'),
                        OutlinedButton(
                            onPressed: () async {
                              final time = await showTimePicker(
                                  context: dialog,
                                  initialTime: TimeOfDay(
                                      hour: (end ~/ 60).clamp(0, 23),
                                      minute: end % 60));
                              if (time != null) {
                                update(
                                    () => end = time.hour * 60 + time.minute);
                              }
                            },
                            child: const Text('اختيار وقت النهاية')),
                        if (selected.isEmpty ||
                            start == end ||
                            (fromDate != null &&
                                untilDate != null &&
                                fromDate!.isAfter(untilDate!)))
                          Text(
                              'اختر يومًا، وتأكد من اختلاف وقتي البداية والنهاية وصحة ترتيب التاريخ.',
                              style: TextStyle(
                                  color: Theme.of(context).colorScheme.error)),
                      ]))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialog, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: selected.isEmpty ||
                                start == end ||
                                (fromDate != null &&
                                    untilDate != null &&
                                    fromDate!.isAfter(untilDate!))
                            ? null
                            : () => Navigator.pop(dialog, true),
                        child: const Text('حفظ القاعدة'))
                  ],
                )));
    if (accepted != true || !mounted) return;
    final rules =
        Map<String, dynamic>.from(prefs['cardVisibilityRules'] as Map? ?? {});
    rules[id] = {
      'enabled': enabled,
      'startMinute': start,
      'endMinute': end,
      'weekdays': selected.toList()..sort(),
      if (fromDate != null)
        'fromDate':
            '${fromDate!.year.toString().padLeft(4, '0')}-${fromDate!.month.toString().padLeft(2, '0')}-${fromDate!.day.toString().padLeft(2, '0')}',
      if (untilDate != null)
        'untilDate':
            '${untilDate!.year.toString().padLeft(4, '0')}-${untilDate!.month.toString().padLeft(2, '0')}-${untilDate!.day.toString().padLeft(2, '0')}',
    };
    await _save({...prefs, 'cardVisibilityRules': rules});
  }

  Future<void> _contextRule(String id) async {
    var selected =
        (prefs['cardContextRules'] as Map?)?[id]?.toString() ?? 'always';
    final accepted = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, change) => AlertDialog(
                  title: Text('سياق ظهور ${HomeLayout.labels[id]}'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text(
                        'شرط العرض يخص واجهة الطالب فقط، ولا يمنح أي صلاحية للوصول إلى البيانات.'),
                    RadioGroup<String>(
                      groupValue: selected,
                      onChanged: (value) {
                        if (value != null) change(() => selected = value);
                      },
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        for (final option in const <String, String>{
                          'always': 'دائمًا (مع مراعاة الجدولة)',
                          'tasks': 'عندما توجد مهام دراسية',
                          'no_tasks': 'عندما لا توجد مهام دراسية',
                          'assessments': 'عندما توجد نتائج اختبارات',
                        }.entries)
                          RadioListTile<String>(
                              title: Text(option.value), value: option.key),
                      ]),
                    ),
                  ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('حفظ'))
                  ],
                )));
    if (accepted != true || !mounted) return;
    await _save({
      ...prefs,
      'cardContextRules': {
        ...Map<String, dynamic>.from(prefs['cardContextRules'] as Map? ?? {}),
        id: selected,
      }
    });
  }

  Future<void> _commitResize(String id) async {
    final height = _resizeDraft.remove(id);
    final dx = _resizeDx.remove(id) ?? 0;
    if (height == null || busy) return;
    final widths = Map<String, dynamic>.from(prefs['cardWidth'] as Map? ?? {});
    if (dx.abs() >= 45) widths[id] = dx > 0 ? 'full' : 'half';
    await _save({
      ...prefs,
      'cardWidth': widths,
      'cardMinHeights': {
        ...Map<String, dynamic>.from(prefs['cardMinHeights'] as Map? ?? {}),
        id: height.clamp(0.0, 500.0)
      },
    });
  }

  Future<void> _size(String id) async {
    var scale = ((prefs['cardScale'] as Map)[id] as num?)?.toDouble() ?? 1.0;
    var minHeight =
        ((prefs['cardMinHeights'] as Map?)?[id] as num?)?.toDouble() ?? 0.0;
    var half = (prefs['cardWidth'] as Map)[id] == 'half' ||
        ((prefs['cardWidth'] as Map)[id] == null &&
            !const {'welcome', 'smart_day', 'quick_actions'}.contains(id));
    final accepted = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, change) => AlertDialog(
                  title: Text('حجم بطاقة ${HomeLayout.labels[id]}'),
                  content: SizedBox(
                      width: 400,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text('حجم الحشوة الداخلية: ${(scale * 100).round()}%'),
                        Slider(
                            value: scale,
                            min: .85,
                            max: 1.3,
                            divisions: 9,
                            label: '${(scale * 100).round()}%',
                            onChanged: (v) => change(() => scale = v)),
                        Text(
                            'الارتفاع الأدنى: ${minHeight.round() == 0 ? 'تلقائي' : '${minHeight.round()} بكسل'}'),
                        Slider(
                            value: minHeight,
                            min: 0,
                            max: 500,
                            divisions: 20,
                            onChanged: (v) => change(() => minHeight = v)),
                        Wrap(spacing: 6, children: [
                          for (final preset in const <int>[
                            0,
                            120,
                            200,
                            320,
                            480
                          ])
                            ActionChip(
                                label:
                                    Text(preset == 0 ? 'تلقائي' : '$preset px'),
                                onPressed: () => change(
                                    () => minHeight = preset.toDouble())),
                        ]),
                        Row(children: [
                          IconButton(
                              tooltip: 'تقليل الارتفاع 10 بكسل',
                              onPressed: () => change(() => minHeight =
                                  (minHeight - 10).clamp(0, 500).toDouble()),
                              icon: const Icon(Icons.remove_circle_outline)),
                          Expanded(
                              child: Text('ضبط دقيق: ${minHeight.round()} بكسل',
                                  textAlign: TextAlign.center)),
                          IconButton(
                              tooltip: 'زيادة الارتفاع 10 بكسل',
                              onPressed: () => change(() => minHeight =
                                  (minHeight + 10).clamp(0, 500).toDouble()),
                              icon: const Icon(Icons.add_circle_outline)),
                        ]),
                        const Text(
                            'الارتفاع الأدنى لا يقص المحتوى؛ تتمدد البطاقة تلقائيًا إذا احتاجت مساحة أكبر.'),
                        SwitchListTile(
                            value: half,
                            title: const Text('نصف عرض في الشاشة الواسعة'),
                            subtitle: const Text(
                                'على الهاتف الضيق تُعرض البطاقة بعرض كامل لمنع تداخل المحتوى.'),
                            onChanged: (v) => change(() => half = v)),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('اعتماد'))
                  ],
                )));
    if (accepted != true || !mounted) return;
    await _save({
      ...prefs,
      'cardMinHeights': {
        ...Map<String, dynamic>.from(prefs['cardMinHeights'] as Map? ?? {}),
        id: minHeight
      },
      'cardScale': {
        ...Map<String, dynamic>.from(prefs['cardScale'] as Map),
        id: scale
      },
      'cardWidth': {
        ...Map<String, dynamic>.from(prefs['cardWidth'] as Map),
        id: half ? 'half' : 'full'
      },
    });
  }

  Future<void> _editCard(String id) async {
    final initial = (prefs['cardTitles'] as Map)[id]?.toString() ?? '';
    final controller = TextEditingController(text: initial);
    var icon = (prefs['cardIcons'] as Map)[id]?.toString() ?? 'dashboard';
    var style = (prefs['cardStyles'] as Map)[id]?.toString() ?? 'soft';
    try {
      final result = await horizonShowDialog<bool>(
          context: context,
          builder: (dialog) => DiscardChangesGuard(
              controllers: [controller],
              child: StatefulBuilder(
                  builder: (dialog, change) => AlertDialog(
                        title: Text('هوية بطاقة ${HomeLayout.labels[id]}'),
                        content: SizedBox(
                            width: 420,
                            child: SingleChildScrollView(
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                  TextField(
                                      controller: controller,
                                      maxLength: 55,
                                      decoration: const InputDecoration(
                                          labelText: 'عنوان إضافي اختياري')),
                                  AcademySelectField<String>(
                                      label: 'أيقونة البطاقة',
                                      icon: Icons.dashboard_customize_outlined,
                                      value:
                                          CatalogVisuals.icons.containsKey(icon)
                                              ? icon
                                              : 'dashboard',
                                      options: {
                                        for (final entry
                                            in CatalogVisuals.icons.entries)
                                          entry.key: entry.key
                                      },
                                      onChanged: (v) => change(
                                          () => icon = v ?? 'dashboard')),
                                  const SizedBox(height: 12),
                                  const Text('أسلوب البطاقة'),
                                  Wrap(spacing: 8, children: [
                                    for (final preset in HomeLayout.cardStyles)
                                      ChoiceChip(
                                          label: Text(preset == 'soft'
                                              ? 'ناعم'
                                              : preset == 'outlined'
                                                  ? 'محدد'
                                                  : 'ملون'),
                                          selected: style == preset,
                                          onSelected: (_) =>
                                              change(() => style = preset))
                                  ]),
                                ]))),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(dialog, false),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () => Navigator.pop(dialog, true),
                              child: const Text('اعتماد'))
                        ],
                      ))));
      if (result != true || !mounted) return;
      final titles = Map<String, dynamic>.from(prefs['cardTitles'] as Map);
      if (controller.text.trim().isEmpty) {
        titles.remove(id);
      } else {
        titles[id] = controller.text.trim();
      }
      await _save({
        ...prefs,
        'cardTitles': titles,
        'cardIcons': {
          ...Map<String, dynamic>.from(prefs['cardIcons'] as Map),
          id: icon
        },
        'cardStyles': {
          ...Map<String, dynamic>.from(prefs['cardStyles'] as Map),
          id: style
        },
      });
    } finally {
      controller.dispose();
    }
  }

  Future<void> _resetCard(String id) async {
    final next = {...prefs};
    for (final key in [
      'cardColors',
      'cardWidth',
      'cardScale',
      'cardMinHeights',
      'cardIcons',
      'cardTitles',
      'cardStyles',
      'cardCorners',
      'cardGradients',
      'cardShadows',
      'cardTextColors',
      'cardIconColors',
      'cardBorderColors',
      'cardGradientEnds',
      'cardOpacity',
      'cardGradientAngles'
    ]) {
      next[key] = Map<String, dynamic>.from(prefs[key] as Map)..remove(id);
    }
    await _save(next);
  }

  Future<void> _saveNamedLayout() async {
    final controller = TextEditingController();
    try {
      final name = await horizonShowDialog<String?>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [controller],
              child: AlertDialog(
                  title: const Text('حفظ التصميم الحالي'),
                  content: TextField(
                      controller: controller,
                      maxLength: 40,
                      decoration: const InputDecoration(
                          labelText: 'اسم التصميم المخصص')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () =>
                            Navigator.pop(ctx, controller.text.trim()),
                        child: const Text('حفظ'))
                  ])));
      if (name == null || name.isEmpty || !mounted) return;
      final saved = Map<String, dynamic>.from(prefs['savedLayouts'] as Map);
      if (saved.length >= 8 && !saved.containsKey(name)) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'الحد الأقصى ثمانية تصميمات مخصصة. احذف تصميماً قبل الإضافة.')));
        return;
      }
      if (saved.containsKey(name)) {
        final yes = await horizonShowDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text('استبدال التصميم المحفوظ؟'),
                    content: Text(
                        'سيُستبدل تصميم «$name» فقط؛ لن يتغير ترتيب الأقسام أو محتوى الأكاديمية.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('استبدال'))
                    ]));
        if (yes != true || !mounted) return;
      }
      saved[name] = HomeLayout.snapshot(prefs);
      await _save({...prefs, 'savedLayouts': saved});
    } finally {
      controller.dispose();
    }
  }

  Future<void> _applyNamedLayout(String name) async {
    final saved = prefs['savedLayouts'] as Map;
    final layout = saved[name];
    if (layout is! Map) return;
    final current = Map<String, dynamic>.from(layout);
    await _save({...prefs, ...current});
  }

  Future<void> _deleteNamedLayout(String name) async {
    final ok = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('حذف التصميم المحفوظ؟'),
                content: Text(name),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('حذف'))
                ]));
    if (ok != true || !mounted) return;
    final saved = Map<String, dynamic>.from(prefs['savedLayouts'] as Map)
      ..remove(name);
    await _save({...prefs, 'savedLayouts': saved});
  }

  Future<void> _configureViewport(String viewport) async {
    final stored = HomeLayout.normalizeProfiles(prefs['layoutProfiles']);
    final original = stored[viewport];
    final effective = original is Map
        ? Map<String, dynamic>.from(original)
        : Map<String, dynamic>.from(prefs);
    var visible = HomeLayout.normalize(effective['layoutCards']);
    var density = effective['layoutDensity'] as String? ?? 'comfortable';
    var columns = effective['layoutColumns'] as int? ?? 0;
    var gap = (effective['layoutGap'] as num?)?.toDouble() ?? 12.0;
    final label = const {
      'phone': 'الهاتف',
      'tablet': 'الجهاز اللوحي',
      'desktop': 'الحاسوب'
    }[viewport]!;
    final result = await horizonShowDialog<Map<String, dynamic>>(
        context: context,
        builder: (dialog) => StatefulBuilder(
            builder: (dialog, update) => AlertDialog(
                  title: Text('تخطيط $label'),
                  content: SizedBox(
                      width: 560,
                      height: (MediaQuery.sizeOf(dialog).height * .62)
                          .clamp(260.0, 520.0)
                          .toDouble(),
                      child: HorizonListView.children(children: [
                        Text('الأعمدة: ${columns == 0 ? 'تلقائي' : columns}',
                            style: Theme.of(dialog).textTheme.titleMedium),
                        Slider(
                            value: columns.toDouble(),
                            min: 0,
                            max: 4,
                            divisions: 4,
                            onChanged: (v) =>
                                update(() => columns = v.round())),
                        Text('الفراغ بين البطاقات: ${gap.round()}'),
                        Slider(
                            value: gap,
                            min: 4,
                            max: 30,
                            divisions: 13,
                            onChanged: (v) => update(() => gap = v)),
                        const SizedBox(height: 8),
                        const Text('الكثافة'),
                        Wrap(spacing: 6, runSpacing: 6, children: [
                          for (final mode in HomeLayout.densityModes)
                            ChoiceChip(
                                label: Text(HomeLayout.densityName(mode)),
                                selected: mode == density,
                                onSelected: (_) =>
                                    update(() => density = mode)),
                        ]),
                        const Divider(height: 28),
                        Text('بطاقات $label — ترتيب وإظهار',
                            style: Theme.of(dialog).textTheme.titleMedium),
                        for (var index = 0; index < visible.length; index++)
                          HorizonListRow(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(HomeLayout.labels[visible[index]] ??
                                  visible[index]),
                              trailing: Wrap(spacing: 1, children: [
                                IconButton(
                                    tooltip: 'نقل للأعلى',
                                    icon: const Icon(Icons.arrow_upward),
                                    onPressed: index == 0
                                        ? null
                                        : () => update(() {
                                              final value =
                                                  visible.removeAt(index);
                                              visible.insert(index - 1, value);
                                            })),
                                IconButton(
                                    tooltip: 'نقل للأسفل',
                                    icon: const Icon(Icons.arrow_downward),
                                    onPressed: index == visible.length - 1
                                        ? null
                                        : () => update(() {
                                              final value =
                                                  visible.removeAt(index);
                                              visible.insert(index + 1, value);
                                            })),
                                IconButton(
                                    tooltip: 'إخفاء',
                                    icon: const Icon(
                                        Icons.visibility_off_outlined),
                                    onPressed: () =>
                                        update(() => visible.removeAt(index))),
                              ])),
                        if (visible.isEmpty)
                          const HorizonInlineEmpty(
                              'لا توجد بطاقات ظاهرة لهذا المقاس.'),
                        const SizedBox(height: 8),
                        const Text('البطاقات المخفية'),
                        Wrap(spacing: 6, runSpacing: 6, children: [
                          for (final id in HomeLayout.ids
                              .where((id) => !visible.contains(id)))
                            ActionChip(
                                label: Text(HomeLayout.labels[id] ?? id),
                                avatar: const Icon(Icons.add, size: 16),
                                onPressed: () => update(() => visible.add(id))),
                        ]),
                        const Divider(height: 24),
                        Text('معاينة ترتيب $label',
                            style: Theme.of(dialog).textTheme.titleMedium),
                        Wrap(spacing: 7, runSpacing: 7, children: [
                          for (final id in visible.take(8))
                            Container(
                                width: viewport == 'phone' ? 210 : 120,
                                padding: const EdgeInsets.all(9),
                                decoration: BoxDecoration(
                                    color: Theme.of(dialog)
                                        .colorScheme
                                        .primaryContainer,
                                    borderRadius: AcademyDesignMetrics.scaled(
                                        context, 11)),
                                child: Text(HomeLayout.labels[id] ?? id,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis)),
                        ]),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialog),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(dialog, {
                              'layoutCards': visible,
                              'layoutDensity': density,
                              'layoutColumns': columns,
                              'layoutGap': gap,
                            }),
                        child: const Text('حفظ تخطيط هذا المقاس')),
                  ],
                )));
    if (result == null || !mounted) return;
    stored[viewport] = result;
    await _save({...prefs, 'layoutProfiles': stored});
  }

  Future<void> _clearViewport(String viewport) async {
    final stored = HomeLayout.normalizeProfiles(prefs['layoutProfiles'])
      ..remove(viewport);
    await _save({...prefs, 'layoutProfiles': stored});
  }

  // Accessible alternative to drag-and-drop on touch screens and desktop.
  Future<void> _moveCard(String id, int direction) async {
    final cards = HomeLayout.normalize(prefs['layoutCards']);
    final from = cards.indexOf(id);
    final to = from + direction;
    if (from < 0 || to < 0 || to >= cards.length) return;
    final reordered = [...cards];
    final item = reordered.removeAt(from);
    reordered.insert(to, item);
    await _save({...prefs, 'layoutCards': reordered});
  }

  Future<void> _showAllCards() async {
    final current = HomeLayout.normalize(prefs['layoutCards']);
    final missing = HomeLayout.ids.where((id) => !current.contains(id));
    await _save({
      ...prefs,
      'layoutCards': [...current, ...missing]
    });
  }

  Future<void> _hideAllCards() async {
    final approved = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('إخفاء جميع البطاقات؟'),
              content: const Text(
                  'سيُحفظ التخطيط فارغًا. يمكنك استعادة البطاقات في أي وقت، أو التراجع عن التعديل.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('إخفاء البطاقات')),
              ],
            ));
    if (approved == true && mounted) {
      await _save({...prefs, 'layoutCards': <String>[]});
    }
  }

  Future<void> _editCustomCard(String id) async {
    if (!HomeLayout.customIds.contains(id) || busy || error != null) return;
    final titles = Map<String, dynamic>.from(prefs['cardTitles'] as Map? ?? {});
    final content =
        Map<String, dynamic>.from(prefs['customCardContent'] as Map? ?? {});
    final title = TextEditingController(
        text: titles[id]?.toString() ?? HomeLayout.labels[id]);
    final body = TextEditingController(text: content[id]?.toString() ?? '');
    final kinds =
        Map<String, dynamic>.from(prefs['customCardKinds'] as Map? ?? {});
    var kind = kinds[id]?.toString() ?? 'note';
    try {
      final accepted = await showSettledDialog<bool>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [title, body],
              child: StatefulBuilder(
                  builder: (ctx, refresh) => AlertDialog(
                        title:
                            const Text('مكتبة البطاقات • مكونات قابلة للتكوين'),
                        content: SizedBox(
                            width: 430,
                            child: SingleChildScrollView(
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                  const Text(
                                      'اختر نوع المكوّن. تُحفظ البيانات محليًا، دون تنفيذ شيفرات أو تحميل روابط.'),
                                  AcademyDropdownFormField<String>(
                                      isExpanded: true,
                                      initialValue: kind,
                                      decoration: const InputDecoration(
                                          labelText: 'نوع البطاقة'),
                                      items: const [
                                        DropdownMenuItem(
                                            value: 'note',
                                            child: Text('ملاحظة ونص')),
                                        DropdownMenuItem(
                                            value: 'checklist',
                                            child: Text(
                                                'قائمة تحقق (سطر لكل عنصر)')),
                                        DropdownMenuItem(
                                            value: 'metric',
                                            child: Text('مؤشر وقيمة')),
                                        DropdownMenuItem(
                                            value: 'quote',
                                            child: Text('اقتباس ملهم')),
                                      ],
                                      onChanged: (value) {
                                        if (value != null) {
                                          refresh(() => kind = value);
                                        }
                                      }),
                                  const SizedBox(height: 10),
                                  TextField(
                                      controller: title,
                                      maxLength: 55,
                                      decoration: const InputDecoration(
                                          labelText: 'عنوان البطاقة')),
                                  TextField(
                                      controller: body,
                                      maxLength: 1200,
                                      maxLines: 6,
                                      decoration: InputDecoration(
                                          labelText: kind == 'checklist'
                                              ? 'العناصر: عنصر في كل سطر'
                                              : kind == 'metric'
                                                  ? 'القيمة الرئيسية (مثال: 85%)'
                                                  : 'محتوى البطاقة')),
                                ]))),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('حفظ البطاقة'))
                        ],
                      ))));
      if (accepted != true || !mounted || title.text.trim().isEmpty) return;
      titles[id] = title.text.trim();
      content[id] = body.text.trim();
      kinds[id] = kind;
      final cards = HomeLayout.normalize(prefs['layoutCards']);
      await _save({
        ...prefs,
        'cardTitles': titles,
        'customCardContent': content,
        'customCardKinds': kinds,
        'layoutCards': cards.contains(id) ? cards : [...cards, id]
      });
    } finally {
      title.dispose();
      body.dispose();
    }
  }

  /// Duplicate only user-authored content, never academic or protected records.
  Future<void> _duplicateCustomCard(String source) async {
    if (!HomeLayout.customIds.contains(source) || busy || error != null) return;
    final visible = HomeLayout.normalize(prefs['layoutCards']);
    final target = HomeLayout.customIds
        .firstWhere((id) => !visible.contains(id), orElse: () => '');
    if (target.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:
                Text('كل خانات البطاقات المخصصة مستخدمة. أخفِ بطاقة أولًا.')));
      }
      return;
    }
    final titles = Map<String, dynamic>.from(prefs['cardTitles'] as Map? ?? {});
    final contents =
        Map<String, dynamic>.from(prefs['customCardContent'] as Map? ?? {});
    final kinds =
        Map<String, dynamic>.from(prefs['customCardKinds'] as Map? ?? {});
    titles[target] = '${titles[source] ?? HomeLayout.labels[source]} (نسخة)';
    contents[target] = contents[source] ?? '';
    kinds[target] = kinds[source] ?? 'note';
    await _save({
      ...prefs,
      'cardTitles': titles,
      'customCardContent': contents,
      'customCardKinds': kinds,
      'layoutCards': [...visible, target]
    });
  }

  Widget _previewCard(String id) {
    final hex = (prefs['cardColors'] as Map)[id]?.toString();
    final parsed = hex == null ? null : int.tryParse('FF$hex', radix: 16);
    final tint =
        parsed == null ? Theme.of(context).colorScheme.primary : Color(parsed);
    final style = (prefs['cardStyles'] as Map)[id]?.toString() ?? 'soft';
    final scale = ((prefs['cardScale'] as Map)[id] as num?)?.toDouble() ?? 1.0;
    final corner =
        ((prefs['cardCorners'] as Map)[id] as num?)?.toDouble() ?? 16.0;
    return Stack(children: [
      Semantics(
          button: true,
          label: 'تعديل ${HomeLayout.labels[id]}',
          child: InkWell(
            borderRadius: BorderRadius.circular(corner),
            onTap: busy || error != null ? null : () => _editCard(id),
            child: Container(
              constraints: BoxConstraints(
                  minHeight: (_resizeDraft[id] ??
                          (((prefs['cardMinHeights'] as Map?)?[id] as num?)
                                  ?.toDouble() ??
                              0))
                      .clamp(94.0, 500.0)),
              padding: EdgeInsets.all(12 * scale),
              decoration: BoxDecoration(
                  color: HomeCardPalette.background(
                      tint: tint,
                      customized: hex != null,
                      style: style,
                      brightness: Theme.of(context).brightness,
                      surface:
                          Theme.of(context).colorScheme.surfaceContainerLow),
                  border: Border.all(
                      color: HomeCardPalette.border(
                          tint: tint, customized: hex != null, style: style),
                      width: style == 'outlined' ? 1.8 : 1),
                  borderRadius: BorderRadius.circular(corner)),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                        CatalogVisuals.icon(
                            (prefs['cardIcons'] as Map)[id] ?? 'dashboard'),
                        color: tint,
                        size: 23),
                    const SizedBox(height: 8),
                    Text(
                        (prefs['cardTitles'] as Map)[id]?.toString() ??
                            HomeLayout.labels[id] ??
                            id,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                  ]),
            ),
          )),
      PositionedDirectional(
          end: 2,
          bottom: 2,
          child: Semantics(
              label: 'اسحب لتغيير ارتفاع وعرض البطاقة',
              button: true,
              child: GestureDetector(
                onPanStart: busy
                    ? null
                    : (_) {
                        _resizeDraft[id] =
                            (((prefs['cardMinHeights'] as Map?)?[id] as num?)
                                        ?.toDouble() ??
                                    94)
                                .clamp(94.0, 500.0);
                        _resizeDx[id] = 0;
                      },
                onPanUpdate: busy
                    ? null
                    : (details) => setState(() {
                          _resizeDraft[id] =
                              ((_resizeDraft[id] ?? 94) + details.delta.dy)
                                  .clamp(94.0, 500.0);
                          _resizeDx[id] =
                              (_resizeDx[id] ?? 0) + details.delta.dx;
                        }),
                onPanEnd: busy ? null : (_) => _commitResize(id),
                onPanCancel: () => setState(() {
                  _resizeDraft.remove(id);
                  _resizeDx.remove(id);
                }),
                child: Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primaryContainer,
                        borderRadius: AcademyDesignMetrics.scaled(context, 10)),
                    child: const Icon(Icons.open_in_full, size: 20)),
              )))
    ]);
  }

  Future<void> _editDynamicCard([Map<String, dynamic>? existing]) async {
    if (busy || error != null) return;
    final cards = HomeDynamicCards.normalize(prefs['dynamicCards']);
    if (existing == null && cards.length >= HomeDynamicCards.maxCards) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('وصلت إلى حد حماية التخزين (128 بطاقة).')));
      return;
    }
    final title =
        TextEditingController(text: existing?['title']?.toString() ?? '');
    final body =
        TextEditingController(text: existing?['body']?.toString() ?? '');
    final groupController =
        TextEditingController(text: existing?['group']?.toString() ?? '');
    var kind = existing?['kind']?.toString() ?? 'note';
    var favorite = existing?['favorite'] == true;
    var locked = existing?['locked'] == true;
    var width = existing?['width']?.toString() ?? 'full';
    var tabletSpan =
        existing?['tabletSpan'] as int? ?? HomeDynamicCards.widthUnits(width);
    var desktopSpan =
        existing?['desktopSpan'] as int? ?? HomeDynamicCards.widthUnits(width);
    var height = (existing?['minHeight'] as num?)?.toDouble() ?? 120.0;
    var phoneHeight =
        (existing?['phoneMinHeight'] as num?)?.toDouble() ?? height;
    var tabletHeight =
        (existing?['tabletMinHeight'] as num?)?.toDouble() ?? height;
    var desktopHeight =
        (existing?['desktopMinHeight'] as num?)?.toDouble() ?? height;
    var startHour = existing?['startHour'] as int? ?? 0;
    var endHour = existing?['endHour'] as int? ?? 24;
    var startMinute = existing?['startMinute'] as int? ?? 0;
    var endMinute = existing?['endMinute'] as int? ?? 0;
    var firstDate = existing?['firstDate']?.toString() ?? '';
    var lastDate = existing?['lastDate']?.toString() ?? '';
    var autoContrast = existing?['autoContrast'] != false;
    var cardContext = existing?['context']?.toString() ?? 'always';
    var days =
        HomeDynamicCards.normalizeWeekdays(existing?['weekdays']).toSet();
    var draftComponents = HomeDynamicCards.components(existing?['components']);
    var componentLayout =
        StudioComponentLayout.normalizeMode(existing?['componentLayout']);
    var componentCanvasLayouts =
        StudioComponentCanvas.normalize(existing?['componentCanvasLayouts']);
    var canvasDevice = 'phone';
    String selectedPalette = 'midnight';
    var padding = (existing?['padding'] as num?)?.toDouble() ?? 12.0;
    var opacity = (existing?['opacity'] as num?)?.toDouble() ?? 1.0;
    var alignment = existing?['alignment']?.toString() ?? 'start';
    var backgroundColor = existing?['backgroundColor']?.toString() ?? '#202C46';
    var foregroundColor = existing?['foregroundColor']?.toString() ?? '#FFFFFF';
    var gradientEndColor =
        existing?['gradientEndColor']?.toString() ?? backgroundColor;
    var gradientStrength =
        (existing?['gradientStrength'] as num?)?.toDouble() ?? 0.0;
    var gradientAngle = (existing?['gradientAngle'] as num?)?.toDouble() ?? 0.0;
    var cornerRadius = (existing?['cornerRadius'] as num?)?.toDouble() ?? 16.0;
    var shadowStrength =
        (existing?['shadowStrength'] as num?)?.toDouble() ?? 0.0;
    Color decode(String hex) =>
        Color(int.parse(hex.substring(1), radix: 16) | 0xFF000000);
    String encode(Color c) =>
        '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
    double contrast(Color a, Color b) {
      final aa = a.computeLuminance() + 0.05;
      final bb = b.computeLuminance() + 0.05;
      return aa > bb ? aa / bb : bb / aa;
    }

    try {
      final ok = await showSettledDialog<bool>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [title, body, groupController],
              child: StatefulBuilder(
                  builder: (ctx, refresh) => AlertDialog(
                        title: Text(existing == null
                            ? 'إنشاء بطاقة جديدة'
                            : 'تعديل البطاقة'),
                        content: SizedBox(
                            width: 440,
                            child: SingleChildScrollView(
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                  TextField(
                                      controller: groupController,
                                      maxLength: 32,
                                      onChanged: (_) => refresh(() {}),
                                      decoration: const InputDecoration(
                                          labelText:
                                              'مجموعة البطاقة (اختياري)')),
                                  SwitchListTile(
                                      title: const Text('مفضلة'),
                                      value: favorite,
                                      onChanged: (v) =>
                                          refresh(() => favorite = v)),
                                  SwitchListTile(
                                      title: const Text(
                                          'قفل البطاقة من العمليات الجماعية'),
                                      value: locked,
                                      onChanged: (v) =>
                                          refresh(() => locked = v)),
                                  AcademyDropdownFormField<String>(
                                      isExpanded: true,
                                      initialValue: kind,
                                      decoration: const InputDecoration(
                                          labelText: 'نوع البطاقة'),
                                      items: const [
                                        DropdownMenuItem(
                                            value: 'note', child: Text('نص')),
                                        DropdownMenuItem(
                                            value: 'checklist',
                                            child: Text('قائمة')),
                                        DropdownMenuItem(
                                            value: 'metric',
                                            child: Text('مؤشر')),
                                        DropdownMenuItem(
                                            value: 'quote',
                                            child: Text('اقتباس')),
                                      ],
                                      onChanged: (v) {
                                        if (v != null) refresh(() => kind = v);
                                      }),
                                  TextField(
                                      controller: title,
                                      maxLength: 55,
                                      onChanged: (_) => refresh(() {}),
                                      decoration: const InputDecoration(
                                          labelText: 'العنوان')),
                                  TextField(
                                      controller: body,
                                      maxLength: 2000,
                                      maxLines: 5,
                                      decoration: const InputDecoration(
                                          labelText: 'المحتوى')),
                                  const SizedBox(height: 12),
                                  AcademyDropdownFormField<String>(
                                      isExpanded: true,
                                      initialValue: width,
                                      decoration: const InputDecoration(
                                          labelText: 'عرض البطاقة'),
                                      items: const [
                                        DropdownMenuItem(
                                            value: 'full', child: Text('كامل')),
                                        DropdownMenuItem(
                                            value: 'half',
                                            child: Text('نصف الشبكة')),
                                        DropdownMenuItem(
                                            value: 'third',
                                            child: Text('ثلث الشبكة')),
                                        DropdownMenuItem(
                                            value: 'two_thirds',
                                            child: Text('ثلثا الشبكة'))
                                      ],
                                      onChanged: (v) {
                                        if (v != null) refresh(() => width = v);
                                      }),
                                  const SizedBox(height: 8),
                                  Text(
                                      'عرض مستقل للأجهزة اللوحية: $tabletSpan من 6 أعمدة'),
                                  Slider(
                                      min: 1,
                                      max: 6,
                                      divisions: 5,
                                      value: tabletSpan.toDouble(),
                                      onChanged: (v) => refresh(
                                          () => tabletSpan = v.round())),
                                  Text(
                                      'عرض مستقل للكمبيوتر: $desktopSpan من 6 أعمدة'),
                                  Slider(
                                      min: 1,
                                      max: 6,
                                      divisions: 5,
                                      value: desktopSpan.toDouble(),
                                      onChanged: (v) => refresh(
                                          () => desktopSpan = v.round())),
                                  Text(
                                      'الارتفاع الأساسي: ${height.round()} بكسل'),
                                  Slider(
                                      min: 90,
                                      max: 600,
                                      divisions: 51,
                                      value: height,
                                      onChanged: (v) =>
                                          refresh(() => height = v)),
                                  const Text(
                                      'أبعاد مستقلة للجهاز — للحفاظ على العرض المتجاوب'),
                                  Text(
                                      'ارتفاع الهاتف: ${phoneHeight.round()} بكسل'),
                                  Slider(
                                      min: 90,
                                      max: 600,
                                      divisions: 51,
                                      value: phoneHeight.clamp(90.0, 600.0),
                                      onChanged: (v) =>
                                          refresh(() => phoneHeight = v)),
                                  Text(
                                      'ارتفاع اللوحي: ${tabletHeight.round()} بكسل'),
                                  Slider(
                                      min: 90,
                                      max: 600,
                                      divisions: 51,
                                      value: tabletHeight.clamp(90.0, 600.0),
                                      onChanged: (v) =>
                                          refresh(() => tabletHeight = v)),
                                  Text(
                                      'ارتفاع الحاسوب: ${desktopHeight.round()} بكسل'),
                                  Slider(
                                      min: 90,
                                      max: 600,
                                      divisions: 51,
                                      value: desktopHeight.clamp(90.0, 600.0),
                                      onChanged: (v) =>
                                          refresh(() => desktopHeight = v)),
                                  Text(
                                      'الظهور من الساعة $startHour حتى $endHour'),
                                  Row(children: [
                                    Expanded(
                                        child: AcademyDropdownFormField<int>(
                                            isExpanded: true,
                                            initialValue: startHour,
                                            decoration: const InputDecoration(
                                                labelText: 'من'),
                                            items: [
                                              for (var h = 0; h < 24; h++)
                                                DropdownMenuItem(
                                                    value: h,
                                                    child: Text('$h:00'))
                                            ],
                                            onChanged: (v) {
                                              if (v != null) {
                                                refresh(() => startHour = v);
                                              }
                                            })),
                                    const SizedBox(width: 12),
                                    Expanded(
                                        child: AcademyDropdownFormField<int>(
                                            isExpanded: true,
                                            initialValue: endHour,
                                            decoration: const InputDecoration(
                                                labelText: 'إلى'),
                                            items: [
                                              for (var h = 1; h <= 24; h++)
                                                DropdownMenuItem(
                                                    value: h,
                                                    child: Text('$h:00'))
                                            ],
                                            onChanged: (v) {
                                              if (v != null) {
                                                refresh(() => endHour = v);
                                              }
                                            }))
                                  ]),
                                  const SizedBox(height: 8),
                                  Row(children: [
                                    Expanded(
                                        child: AcademyDropdownFormField<int>(
                                            isExpanded: true,
                                            initialValue: startMinute,
                                            decoration: const InputDecoration(
                                                labelText: 'دقيقة البداية'),
                                            items: [
                                              for (var m = 0; m < 60; m++)
                                                DropdownMenuItem(
                                                    value: m, child: Text('$m'))
                                            ],
                                            onChanged: (v) {
                                              if (v != null) {
                                                refresh(() => startMinute = v);
                                              }
                                            })),
                                    const SizedBox(width: 8),
                                    Expanded(
                                        child: AcademyDropdownFormField<int>(
                                            isExpanded: true,
                                            initialValue: endMinute,
                                            decoration: const InputDecoration(
                                                labelText: 'دقيقة النهاية'),
                                            items: [
                                              for (var m = 0; m < 60; m++)
                                                DropdownMenuItem(
                                                    value: m, child: Text('$m'))
                                            ],
                                            onChanged: (v) {
                                              if (v != null) {
                                                refresh(() => endMinute = v);
                                              }
                                            }))
                                  ]),
                                  const SizedBox(height: 8),
                                  TextFormField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      initialValue: firstDate,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'تاريخ بداية الظهور (اختياري)',
                                          hintText: '2026-11-19'),
                                      onChanged: (v) =>
                                          refresh(() => firstDate = v.trim())),
                                  TextFormField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      initialValue: lastDate,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'تاريخ نهاية الظهور (اختياري)',
                                          hintText: '2026-12-19'),
                                      onChanged: (v) =>
                                          refresh(() => lastDate = v.trim())),
                                  if (!HomeDynamicCards.validDateWindow(
                                      firstDate, lastDate))
                                    Text(
                                        'تحقق من صيغة التاريخ YYYY-MM-DD وترتيب البداية والنهاية.',
                                        style: TextStyle(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .error)),
                                  const SizedBox(height: 8),
                                  const Text('قوالب المظهر المهني للبطاقة',
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold)),
                                  Wrap(spacing: 6, children: [
                                    for (final palette in StudioAppearanceEngine
                                        .palettes.entries)
                                      ActionChip(
                                          label: Text(palette.key),
                                          onPressed: () => refresh(() {
                                                selectedPalette = palette.key;
                                                backgroundColor = palette
                                                    .value['backgroundColor']!;
                                                foregroundColor = palette
                                                    .value['foregroundColor']!;
                                                gradientEndColor = palette
                                                    .value['gradientEndColor']!;
                                                gradientStrength = 0.30;
                                                autoContrast = true;
                                              }))
                                  ]),
                                  Text('القالب المختار: $selectedPalette'),
                                  SwitchListTile(
                                      title: const Text(
                                          'حماية وضوح النص تلقائيًا'),
                                      subtitle: const Text(
                                          'اختيار لون نص واضح عند ضعف التباين'),
                                      value: autoContrast,
                                      onChanged: (v) =>
                                          refresh(() => autoContrast = v)),
                                  const SizedBox(height: 12),
                                  AcademyDropdownFormField<String>(
                                      isExpanded: true,
                                      initialValue: cardContext,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'قاعدة الظهور حسب الدراسة'),
                                      items: const [
                                        DropdownMenuItem(
                                            value: 'always',
                                            child: Text('دائمًا')),
                                        DropdownMenuItem(
                                            value: 'tasks',
                                            child: Text('عند وجود مهام')),
                                        DropdownMenuItem(
                                            value: 'no_tasks',
                                            child: Text('عند عدم وجود مهام')),
                                        DropdownMenuItem(
                                            value: 'results',
                                            child: Text(
                                                'عند وجود نتائج اختبارات')),
                                      ],
                                      onChanged: (v) {
                                        if (v != null) {
                                          refresh(() => cardContext = v);
                                        }
                                      }),
                                  const SizedBox(height: 8),
                                  const Text('أيام الظهور'),
                                  if (days.isEmpty)
                                    Text('اختر يومًا واحدًا على الأقل.',
                                        style: TextStyle(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .error)),
                                  Wrap(spacing: 4, children: [
                                    for (var d = 1; d <= 7; d++)
                                      FilterChip(
                                          label: Text([
                                            'الإثنين',
                                            'الثلاثاء',
                                            'الأربعاء',
                                            'الخميس',
                                            'الجمعة',
                                            'السبت',
                                            'الأحد'
                                          ][d - 1]),
                                          selected: days.contains(d),
                                          onSelected: (v) => refresh(() {
                                                if (v) {
                                                  days.add(d);
                                                } else {
                                                  days.remove(d);
                                                }
                                              }))
                                  ]),
                                  const Divider(),
                                  Text(
                                      'الحشوة الداخلية: ${padding.round()} بكسل'),
                                  Slider(
                                      value: padding.clamp(0.0, 40.0),
                                      min: 0,
                                      max: 40,
                                      divisions: 40,
                                      onChanged: (v) =>
                                          refresh(() => padding = v)),
                                  Text(
                                      'شفافية البطاقة: ${(opacity * 100).round()}%'),
                                  Slider(
                                      value: opacity.clamp(0.2, 1.0),
                                      min: 0.2,
                                      max: 1,
                                      divisions: 16,
                                      onChanged: (v) =>
                                          refresh(() => opacity = v)),
                                  AcademyDropdownFormField<String>(
                                      isExpanded: true,
                                      initialValue: alignment,
                                      decoration: const InputDecoration(
                                          labelText: 'محاذاة المحتوى'),
                                      items: const [
                                        DropdownMenuItem(
                                            value: 'start',
                                            child: Text('بداية')),
                                        DropdownMenuItem(
                                            value: 'center',
                                            child: Text('وسط')),
                                        DropdownMenuItem(
                                            value: 'end', child: Text('نهاية'))
                                      ],
                                      onChanged: (v) {
                                        if (v != null) {
                                          refresh(() => alignment = v);
                                        }
                                      }),
                                  const Text(
                                      'ألوان البطاقة — اختر اللون من اللوحة'),
                                  for (final channel in const [
                                    'background',
                                    'foreground'
                                  ])
                                    Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(channel == 'background'
                                              ? 'لون الخلفية'
                                              : 'لون النص'),
                                          Wrap(spacing: 6, children: [
                                            for (final hex in const [
                                              '#202C46',
                                              '#34446B',
                                              '#4A356E',
                                              '#145C63',
                                              '#23624A',
                                              '#78462C',
                                              '#FFFFFF',
                                              '#F5E8CC',
                                              '#141923',
                                              '#202020'
                                            ])
                                              InkWell(
                                                  onTap: () => refresh(() {
                                                        if (channel ==
                                                            'background') {
                                                          backgroundColor = hex;
                                                        } else {
                                                          foregroundColor = hex;
                                                        }
                                                      }),
                                                  child: Container(
                                                      width: 30,
                                                      height: 30,
                                                      margin: const EdgeInsets.all(
                                                          3),
                                                      decoration: BoxDecoration(
                                                          color: Color(
                                                              int.parse(hex.substring(1), radix: 16) |
                                                                  0xFF000000),
                                                          border: Border.all(
                                                              color: Theme.of(ctx)
                                                                  .colorScheme
                                                                  .outline),
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                  8)),
                                                      child: (channel == 'background' ? backgroundColor : foregroundColor) == hex
                                                          ? const Icon(Icons.check,
                                                              size: 17,
                                                              color: Colors.amber)
                                                          : null)),
                                          ]),
                                        ]),
                                  const Divider(),
                                  Text('استوديو الألوان المتقدم',
                                      style:
                                          Theme.of(ctx).textTheme.titleMedium),
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.contrast_outlined),
                                    label: const Text(
                                        'تصحيح تباين النص تلقائيًا للخلفية والتدرج'),
                                    onPressed: () => refresh(() =>
                                        foregroundColor = StudioAppearanceEngine
                                            .bestForeground(backgroundColor,
                                                gradientEnd:
                                                    gradientStrength > 0
                                                        ? gradientEndColor
                                                        : null)),
                                  ),
                                  for (final channel in const [
                                    'background',
                                    'foreground',
                                    'gradient'
                                  ])
                                    Builder(builder: (ctx) {
                                      final current = channel == 'background'
                                          ? backgroundColor
                                          : channel == 'foreground'
                                              ? foregroundColor
                                              : gradientEndColor;
                                      final hsv =
                                          HSVColor.fromColor(decode(current));
                                      void update(HSVColor next) => refresh(() {
                                            if (channel == 'background') {
                                              backgroundColor =
                                                  encode(next.toColor());
                                            } else if (channel ==
                                                'foreground') {
                                              foregroundColor =
                                                  encode(next.toColor());
                                            } else {
                                              gradientEndColor =
                                                  encode(next.toColor());
                                            }
                                          });
                                      return Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(channel == 'background'
                                                ? 'الخلفية'
                                                : channel == 'foreground'
                                                    ? 'النص'
                                                    : 'نهاية التدرج'),
                                            Container(
                                                height: 16,
                                                decoration: BoxDecoration(
                                                    color: decode(current),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            5))),
                                            Text(
                                                'درجة اللون: ${hsv.hue.round()}°'),
                                            Slider(
                                                min: 0,
                                                max: 360,
                                                value: hsv.hue,
                                                onChanged: (v) =>
                                                    update(hsv.withHue(v))),
                                            Text(
                                                'التشبع: ${(hsv.saturation * 100).round()}%'),
                                            Slider(
                                                min: 0,
                                                max: 1,
                                                value: hsv.saturation,
                                                onChanged: (v) => update(
                                                    hsv.withSaturation(v))),
                                            Text(
                                                'الإضاءة: ${(hsv.value * 100).round()}%'),
                                            Slider(
                                                min: 0,
                                                max: 1,
                                                value: hsv.value,
                                                onChanged: (v) =>
                                                    update(hsv.withValue(v))),
                                          ]);
                                    }),
                                  Text(
                                      'قوة التدرج: ${(gradientStrength * 100).round()}%'),
                                  Slider(
                                      value: gradientStrength,
                                      min: 0,
                                      max: 1,
                                      onChanged: (v) =>
                                          refresh(() => gradientStrength = v)),
                                  Text(
                                      'اتجاه التدرج: ${gradientAngle.round()}°'),
                                  Slider(
                                      value: gradientAngle,
                                      min: 0,
                                      max: 360,
                                      onChanged: (v) =>
                                          refresh(() => gradientAngle = v)),
                                  Text(
                                      'استدارة الزوايا: ${cornerRadius.round()}'),
                                  Slider(
                                      value: cornerRadius,
                                      min: 0,
                                      max: 40,
                                      onChanged: (v) =>
                                          refresh(() => cornerRadius = v)),
                                  Text(
                                      'قوة الظل: ${(shadowStrength * 100).round()}%'),
                                  Slider(
                                      value: shadowStrength,
                                      min: 0,
                                      max: 1,
                                      onChanged: (v) =>
                                          refresh(() => shadowStrength = v)),
                                  Builder(builder: (ctx) {
                                    final ratio = contrast(
                                        decode(backgroundColor),
                                        decode(foregroundColor));
                                    final endRatio = contrast(
                                        decode(gradientEndColor),
                                        decode(foregroundColor));
                                    final safe = ratio >= 4.5 &&
                                        (gradientStrength == 0 ||
                                            endRatio >= 4.5);
                                    return Semantics(
                                        liveRegion: true,
                                        child: Text(
                                            'تباين النص: ${ratio.toStringAsFixed(1)}:1${gradientStrength > 0 ? ' / نهاية التدرج ${endRatio.toStringAsFixed(1)}:1' : ''}${safe ? ' — جيد' : ' — تحذير: قد يصعب قراءة النص'}',
                                            style: TextStyle(
                                                color: safe
                                                    ? Theme.of(ctx)
                                                        .colorScheme
                                                        .primary
                                                    : Theme.of(ctx)
                                                        .colorScheme
                                                        .error)));
                                  }),
                                  const Divider(),
                                  HorizonFlow(spacing: 6, children: [
                                    for (final template in const [
                                      'study',
                                      'performance',
                                      'notes',
                                      'chart',
                                      'live_chart'
                                    ])
                                      OutlinedButton(
                                          onPressed: () => refresh(() {
                                                draftComponents =
                                                    HomeDynamicCards
                                                        .starterComponents(
                                                            template);
                                                componentCanvasLayouts =
                                                    StudioComponentCanvas
                                                        .clearCoordinates(
                                                            componentCanvasLayouts);
                                              }),
                                          child: Text(template == 'study'
                                              ? 'قالب دراسة'
                                              : template == 'performance'
                                                  ? 'قالب مؤشرات'
                                                  : template == 'chart'
                                                      ? 'قالب رسم بياني'
                                                      : template == 'live_chart'
                                                          ? 'رسم مباشر'
                                                          : 'قالب ملاحظات')),
                                  ]),
                                  const SizedBox(height: 8),
                                  AcademyDropdownFormField<String>(
                                      isExpanded: true,
                                      initialValue: componentLayout,
                                      decoration: const InputDecoration(
                                          labelText: 'تخطيط مكونات البطاقة',
                                          helperText:
                                              'يعرض عمودًا واحدًا على الشاشات الضيقة تلقائيًا'),
                                      items: const [
                                        DropdownMenuItem(
                                            value: 'vertical',
                                            child: Text('رأسي مريح')),
                                        DropdownMenuItem(
                                            value: 'twoColumns',
                                            child: Text('عمودان متجاوبان')),
                                        DropdownMenuItem(
                                            value: 'threeColumns',
                                            child: Text('ثلاثة أعمدة متجاوبة')),
                                      ],
                                      onChanged: (value) {
                                        if (value != null) {
                                          refresh(
                                              () => componentLayout = value);
                                        }
                                      }),
                                  const SizedBox(height: 8),
                                  const SizedBox(height: 10),
                                  const Text(
                                      'محرر التموضع الحر للمكونات • مواقع مستقلة لكل جهاز',
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold)),
                                  AcademyDropdownFormField<String>(
                                      isExpanded: true,
                                      initialValue: canvasDevice,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'الجهاز المستهدف للمكونات'),
                                      items: const [
                                        DropdownMenuItem(
                                            value: 'phone',
                                            child: Text('الهاتف')),
                                        DropdownMenuItem(
                                            value: 'tablet',
                                            child: Text('اللوحي')),
                                        DropdownMenuItem(
                                            value: 'desktop',
                                            child: Text('الكمبيوتر'))
                                      ],
                                      onChanged: (v) {
                                        if (v != null) {
                                          refresh(() => canvasDevice = v);
                                        }
                                      }),
                                  SwitchListTile(
                                      dense: true,
                                      title: const Text(
                                          'تفعيل التموضع الحر لهذا الجهاز'),
                                      subtitle: const Text(
                                          'إحداثيات قابلة للسحب وتغيير المقاس دون تداخل؛ عطلها للعودة إلى الأعمدة.'),
                                      value: StudioComponentCanvas.enabled(
                                          componentCanvasLayouts, canvasDevice),
                                      onChanged: (value) => refresh(() =>
                                          componentCanvasLayouts =
                                              StudioComponentCanvas.toggle(
                                                  componentCanvasLayouts,
                                                  canvasDevice,
                                                  value))),
                                  if (StudioComponentCanvas.enabled(
                                          componentCanvasLayouts,
                                          canvasDevice) &&
                                      draftComponents.isNotEmpty)
                                    SizedBox(
                                        height: 290,
                                        child: SingleChildScrollView(
                                            child: StudioComponentCanvasView(
                                          components: draftComponents,
                                          layouts: componentCanvasLayouts,
                                          device: canvasDevice,
                                          builder: (part) => Padding(
                                              padding: const EdgeInsets.all(6),
                                              child: Text(
                                                  '${part['type']} • ${part['content']}',
                                                  maxLines: 3,
                                                  overflow:
                                                      TextOverflow.ellipsis)),
                                          onMove: (index, dx, dy) => refresh(
                                              () => componentCanvasLayouts =
                                                  StudioComponentCanvas.change(
                                                      componentCanvasLayouts,
                                                      draftComponents.length,
                                                      canvasDevice,
                                                      index,
                                                      dx: dx,
                                                      dy: dy)),
                                          onResize: (index, dw, dh) => refresh(
                                              () => componentCanvasLayouts =
                                                  StudioComponentCanvas.change(
                                                      componentCanvasLayouts,
                                                      draftComponents.length,
                                                      canvasDevice,
                                                      index,
                                                      dw: dw,
                                                      dh: dh)),
                                        ))),
                                  if (StudioComponentCanvas.enabled(
                                          componentCanvasLayouts,
                                          canvasDevice) &&
                                      draftComponents.isNotEmpty)
                                    HorizonFlow(
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: [
                                          OutlinedButton.icon(
                                              icon: const Icon(
                                                  Icons.grid_4x4_rounded),
                                              label: const Text(
                                                  'محاذاة إلى شبكة دقيقة'),
                                              onPressed: locked
                                                  ? null
                                                  : () => refresh(() =>
                                                      componentCanvasLayouts =
                                                          StudioComponentCanvas.snap(
                                                              componentCanvasLayouts,
                                                              draftComponents
                                                                  .length,
                                                              canvasDevice,
                                                              locked: locked))),
                                          OutlinedButton.icon(
                                              icon: const Icon(Icons
                                                  .auto_awesome_motion_outlined),
                                              label: const Text(
                                                  'تنظيم المكونات دون تداخل'),
                                              onPressed: locked
                                                  ? null
                                                  : () => refresh(() =>
                                                      componentCanvasLayouts =
                                                          StudioComponentCanvas.pack(
                                                              componentCanvasLayouts,
                                                              draftComponents
                                                                  .length,
                                                              canvasDevice,
                                                              locked: locked))),
                                        ]),
                                  const Text(
                                      'المحاذاة والتنظيم يدويان، ولا يغيران الجهاز الآخر. '
                                      'الترتيب أو الحذف يعيدان ضبط الإحداثيات لمنع ربط الموضع بمكون خاطئ.'),
                                  Row(children: [
                                    Expanded(
                                        child: Text(
                                            'مكونات البطاقة (${draftComponents.length}/24)',
                                            style: Theme.of(ctx)
                                                .textTheme
                                                .titleMedium)),
                                    IconButton(
                                        tooltip: 'إضافة مكون',
                                        icon: const Icon(
                                            Icons.add_circle_outline),
                                        onPressed: draftComponents.length >= 24
                                            ? null
                                            : () => refresh(() {
                                                  draftComponents.add({
                                                    'type': 'text',
                                                    'content': 'مكون جديد',
                                                    'value': 0.0,
                                                    'source': 'tasks_count'
                                                  });
                                                  componentCanvasLayouts =
                                                      StudioComponentCanvas
                                                          .clearCoordinates(
                                                              componentCanvasLayouts);
                                                }))
                                  ]),
                                  ReorderableListView.builder(
                                      shrinkWrap: true,
                                      physics:
                                          const NeverScrollableScrollPhysics(),
                                      buildDefaultDragHandles: false,
                                      itemCount: draftComponents.length,
                                      onReorderItem: (oldIndex, newIndex) =>
                                          refresh(() {
                                            final moved = draftComponents
                                                .removeAt(oldIndex);
                                            draftComponents.insert(
                                                newIndex, moved);
                                            componentCanvasLayouts =
                                                StudioComponentCanvas
                                                    .clearCoordinates(
                                                        componentCanvasLayouts);
                                          }),
                                      itemBuilder: (ctx, i) => Card(
                                          key: ValueKey('component_row_$i'),
                                          child: Padding(
                                              padding: const EdgeInsets.all(8),
                                              child: Column(children: [
                                                Row(children: [
                                                  ReorderableDragStartListener(
                                                      index: i,
                                                      child: const Padding(
                                                          padding:
                                                              EdgeInsets.all(8),
                                                          child: Icon(Icons
                                                              .drag_indicator))),
                                                  Expanded(
                                                      child: AcademyDropdown<
                                                              String>(
                                                          isExpanded: true,
                                                          value:
                                                              draftComponents[i]
                                                                      ['type']
                                                                  as String,
                                                          items: [
                                                            for (final type
                                                                in HomeDynamicCards
                                                                    .componentKinds)
                                                              DropdownMenuItem(
                                                                  value: type,
                                                                  child: Text(
                                                                      type))
                                                          ],
                                                          onChanged: (v) {
                                                            if (v != null) {
                                                              refresh(() =>
                                                                  draftComponents[
                                                                          i][
                                                                      'type'] = v);
                                                            }
                                                          })),
                                                  IconButton(
                                                      tooltip: 'أعلى',
                                                      icon: const Icon(
                                                          Icons.arrow_upward),
                                                      onPressed: i == 0
                                                          ? null
                                                          : () => refresh(() {
                                                                final item =
                                                                    draftComponents
                                                                        .removeAt(
                                                                            i);
                                                                draftComponents
                                                                    .insert(
                                                                        i - 1,
                                                                        item);
                                                                componentCanvasLayouts =
                                                                    StudioComponentCanvas
                                                                        .clearCoordinates(
                                                                            componentCanvasLayouts);
                                                              })),
                                                  IconButton(
                                                      tooltip: 'أسفل',
                                                      icon: const Icon(
                                                          Icons.arrow_downward),
                                                      onPressed: i ==
                                                              draftComponents
                                                                      .length -
                                                                  1
                                                          ? null
                                                          : () => refresh(() {
                                                                final item =
                                                                    draftComponents
                                                                        .removeAt(
                                                                            i);
                                                                draftComponents
                                                                    .insert(
                                                                        i + 1,
                                                                        item);
                                                                componentCanvasLayouts =
                                                                    StudioComponentCanvas
                                                                        .clearCoordinates(
                                                                            componentCanvasLayouts);
                                                              })),
                                                  IconButton(
                                                      tooltip: 'نسخ المكون',
                                                      icon: const Icon(
                                                          Icons.copy_outlined),
                                                      onPressed:
                                                          draftComponents
                                                                      .length >=
                                                                  24
                                                              ? null
                                                              : () =>
                                                                  refresh(() {
                                                                    draftComponents
                                                                        .insert(
                                                                            i + 1,
                                                                            {
                                                                          ...draftComponents[
                                                                              i]
                                                                        });
                                                                    componentCanvasLayouts =
                                                                        StudioComponentCanvas.clearCoordinates(
                                                                            componentCanvasLayouts);
                                                                  })),
                                                  IconButton(
                                                      tooltip: 'حذف المكون',
                                                      icon: const Icon(
                                                          Icons.delete_outline),
                                                      onPressed: () =>
                                                          refresh(() {
                                                            draftComponents
                                                                .removeAt(i);
                                                            componentCanvasLayouts =
                                                                StudioComponentCanvas
                                                                    .clearCoordinates(
                                                                        componentCanvasLayouts);
                                                          })),
                                                ]),
                                                TextFormField(
                                                    key: ValueKey(
                                                        'component_${i}_${draftComponents[i]['type']}'),
                                                    initialValue:
                                                        draftComponents[i]
                                                                ['content']
                                                            as String,
                                                    maxLength: 2000,
                                                    decoration:
                                                        const InputDecoration(
                                                            labelText:
                                                                'نص المكون'),
                                                    onChanged: (v) =>
                                                        draftComponents[i]
                                                            ['content'] = v),
                                                SwitchListTile(
                                                    dense: true,
                                                    title: const Text(
                                                        'إظهار هذا المكون'),
                                                    value: draftComponents[i]
                                                            ['visible'] !=
                                                        false,
                                                    onChanged: (value) =>
                                                        refresh(() =>
                                                            draftComponents[i][
                                                                    'visible'] =
                                                                value)),
                                                Text(
                                                    'مساحة المكون داخل الصف: ${StudioComponentLayout.normalizeSpan(draftComponents[i]['gridSpan'])} من 3'),
                                                Slider(
                                                    min: 1,
                                                    max: 3,
                                                    divisions: 2,
                                                    value: StudioComponentLayout
                                                            .normalizeSpan(
                                                                draftComponents[
                                                                        i]
                                                                    [
                                                                    'gridSpan'])
                                                        .toDouble(),
                                                    onChanged: (value) =>
                                                        refresh(() =>
                                                            draftComponents[i]
                                                                    [
                                                                    'gridSpan'] =
                                                                value.round())),
                                                if (draftComponents[i]
                                                        ['type'] ==
                                                    'image') ...[
                                                  Text(StudioCardMedia.decode(
                                                              draftComponents[i]
                                                                  ['data']) ==
                                                          null
                                                      ? 'لا توجد صورة صالحة (PNG/JPEG فقط، حتى 96 كيلوبايت)'
                                                      : 'الصورة محفوظة محليًا داخل نسخة تصميم البطاقة'),
                                                  OutlinedButton.icon(
                                                      icon: const Icon(
                                                          Icons.image_outlined),
                                                      label: const Text(
                                                          'اختيار صورة صغيرة من الجهاز'),
                                                      onPressed: () async {
                                                        try {
                                                          final result = await FilePicker
                                                              .platform
                                                              .pickFiles(
                                                                  type: FileType
                                                                      .custom,
                                                                  allowedExtensions: [
                                                                    'png',
                                                                    'jpg',
                                                                    'jpeg'
                                                                  ],
                                                                  withData:
                                                                      true);
                                                          if (result == null ||
                                                              !ctx.mounted) {
                                                            return;
                                                          }
                                                          final bytes = result
                                                              .files
                                                              .single
                                                              .bytes;
                                                          final encoded = bytes ==
                                                                  null
                                                              ? null
                                                              : StudioCardMedia
                                                                  .encode(
                                                                      bytes);
                                                          if (encoded == null) {
                                                            if (!mounted) {
                                                              return;
                                                            }
                                                            ScaffoldMessenger
                                                                    .of(context)
                                                                .showSnackBar(
                                                                    const SnackBar(
                                                                        content:
                                                                            Text('صورة غير صالحة أو أكبر من 96 كيلوبايت.')));
                                                            return;
                                                          }
                                                          refresh(() =>
                                                              draftComponents[i]
                                                                      ['data'] =
                                                                  encoded);
                                                        } catch (_) {
                                                          if (ctx.mounted) {
                                                            if (!mounted) {
                                                              return;
                                                            }
                                                            ScaffoldMessenger
                                                                    .of(context)
                                                                .showSnackBar(
                                                                    const SnackBar(
                                                                        content:
                                                                            Text('تعذر قراءة الصورة من الجهاز.')));
                                                          }
                                                        }
                                                      }),
                                                  OutlinedButton.icon(
                                                      icon: const Icon(Icons
                                                          .collections_outlined),
                                                      label: const Text(
                                                          'اختيار صورة محفوظة من المكتبة'),
                                                      onPressed: () async {
                                                        final available = _mediaListing()
                                                            .where((row) =>
                                                                (row[
                                                                            'mime']
                                                                        as String)
                                                                    .startsWith(
                                                                        'image/') &&
                                                                row['size']
                                                                    is int &&
                                                                row['size'] <=
                                                                    StudioCardMedia
                                                                        .maxBytes)
                                                            .toList();
                                                        if (available.isEmpty) {
                                                          _studioMessage(
                                                              'لا توجد صور صالحة وصغيرة بما يكفي لدمجها داخل البطاقة.');
                                                          return;
                                                        }
                                                        final chosen = await horizonShowDialog<
                                                                String>(
                                                            context: context,
                                                            builder: (dialog) =>
                                                                AlertDialog(
                                                                    title: const Text(
                                                                        'اختيار صورة من المكتبة المحلية'),
                                                                    content: SizedBox(
                                                                        width: 400,
                                                                        child: ListView(shrinkWrap: true, children: [
                                                                          for (final row
                                                                              in available)
                                                                            ListTile(
                                                                                title: Text(row['name'] as String),
                                                                                subtitle: Text('${row['size']} بايت'),
                                                                                onTap: () => Navigator.pop(dialog, row['id'] as String))
                                                                        ])),
                                                                    actions: [
                                                                      TextButton(
                                                                          onPressed: () => Navigator.pop(
                                                                              dialog),
                                                                          child:
                                                                              const Text('إلغاء'))
                                                                    ]));
                                                        if (chosen == null ||
                                                            !ctx.mounted) {
                                                          return;
                                                        }
                                                        try {
                                                          final bytes =
                                                              await StudioMediaLibrary(
                                                                      widget
                                                                          .store)
                                                                  .readVerified(
                                                                      chosen);
                                                          final encoded =
                                                              StudioCardMedia
                                                                  .encode(
                                                                      bytes);
                                                          if (encoded == null) {
                                                            throw const FormatException(
                                                                'صورة غير مدعومة');
                                                          }
                                                          if (ctx.mounted) {
                                                            refresh(() =>
                                                                draftComponents[
                                                                            i][
                                                                        'data'] =
                                                                    encoded);
                                                          }
                                                        } catch (_) {
                                                          _studioMessage(
                                                              'تعذر تحميل الصورة من المكتبة المحلية.');
                                                        }
                                                      }),
                                                  if (StudioCardMedia.decode(
                                                          draftComponents[i]
                                                              ['data']) !=
                                                      null)
                                                    TextButton.icon(
                                                        icon: const Icon(Icons
                                                            .delete_outline),
                                                        label: const Text(
                                                            'حذف الصورة'),
                                                        onPressed: () =>
                                                            refresh(() =>
                                                                draftComponents[
                                                                        i]
                                                                    .remove(
                                                                        'data'))),
                                                ],
                                                if (draftComponents[i]
                                                        ['type'] ==
                                                    'remote_media') ...[
                                                  Text(
                                                      'وسيط سحابي خاص بالحساب. يحتاج إنترنت ولا يُخزن الرابط الموقّع داخل البطاقة.'),
                                                  Text(StudioRemoteMedia
                                                          .validId(
                                                              draftComponents[i]
                                                                  ['assetId'])
                                                      ? 'معرّف الوسيط: ${draftComponents[i]['assetId']}'
                                                      : 'لم يُربط أي ملف بعد.'),
                                                  OutlinedButton.icon(
                                                      icon: const Icon(
                                                          Icons.cloud_outlined),
                                                      label: const Text(
                                                          'اختيار صورة/صوت/فيديو/PDF من المكتبة السحابية'),
                                                      onPressed: () async {
                                                        final item =
                                                            await _chooseRemoteMedia();
                                                        if (item != null &&
                                                            ctx.mounted) {
                                                          refresh(() {
                                                            draftComponents[i][
                                                                    'assetId'] =
                                                                item.id;
                                                          });
                                                        }
                                                      }),
                                                  if (StudioRemoteMedia.validId(
                                                      draftComponents[i]
                                                          ['assetId']))
                                                    TextButton(
                                                        onPressed: () => refresh(
                                                            () => draftComponents[
                                                                    i]
                                                                .remove(
                                                                    'assetId')),
                                                        child: const Text(
                                                            'إزالة الربط من المكون فقط')),
                                                ],
                                                SwitchListTile(
                                                    dense: true,
                                                    title: const Text(
                                                        'خلفية خاصة بالمكوّن'),
                                                    value: draftComponents[i][
                                                            'surfaceEnabled'] ==
                                                        true,
                                                    onChanged: (v) => refresh(
                                                        () => draftComponents[i]
                                                                [
                                                                'surfaceEnabled'] =
                                                            v)),
                                                if (draftComponents[i]
                                                        ['surfaceEnabled'] ==
                                                    true)
                                                  Wrap(spacing: 5, children: [
                                                    for (final hex in const [
                                                      '#202C46',
                                                      '#283B61',
                                                      '#0D4036',
                                                      '#33224C',
                                                      '#F5F6FA'
                                                    ])
                                                      ActionChip(
                                                          label: Text(hex),
                                                          onPressed: () =>
                                                              refresh(() =>
                                                                  draftComponents[
                                                                              i]
                                                                          [
                                                                          'surfaceColor'] =
                                                                      hex))
                                                  ]),
                                                if (draftComponents[i]
                                                        ['type'] ==
                                                    'bar_chart')
                                                  const Padding(
                                                      padding:
                                                          EdgeInsets.all(8),
                                                      child: Text(
                                                          'الرسم البياني: اكتب كل عنصر في سطر، مثل: رياضيات: 75 ثم علوم: 60. النسب من 0 إلى 100.')),
                                                if (draftComponents[i]
                                                        ['type'] ==
                                                    'action')
                                                  const Padding(
                                                      padding:
                                                          EdgeInsets.all(8),
                                                      child: Text(
                                                          'زر آمن لنسخ النص فقط؛ لا ينفذ روابط أو أوامر خارجية.')),
                                                if (draftComponents[i]
                                                        ['type'] ==
                                                    'cloud_metric') ...[
                                                  const Text(
                                                      'هذا المؤشر يُقرأ من خادم مصرح به فقط؛ لا تظهر قيمة عند عدم الاتصال أو غياب البيانات. لا يمكن للطالب كتابة الأرقام.'),
                                                  AcademyDropdownFormField<
                                                      String>(
                                                    isExpanded: true,
                                                    initialValue: HomeDynamicCards
                                                            .cloudSources
                                                            .contains(
                                                                draftComponents[
                                                                        i]
                                                                    ['source'])
                                                        ? draftComponents[i]
                                                            ['source'] as String
                                                        : 'cloud_tasks',
                                                    decoration:
                                                        const InputDecoration(
                                                            labelText:
                                                                'مصدر مؤسسي موثق'),
                                                    items: const [
                                                      DropdownMenuItem(
                                                          value: 'cloud_tasks',
                                                          child: Text(
                                                              'عدد المهام المؤسسية')),
                                                      DropdownMenuItem(
                                                          value:
                                                              'cloud_completed',
                                                          child: Text(
                                                              'المهام المنجزة المؤسسية')),
                                                      DropdownMenuItem(
                                                          value:
                                                              'cloud_average_score',
                                                          child: Text(
                                                              'متوسط الأداء المؤسسي')),
                                                      DropdownMenuItem(
                                                          value:
                                                              'cloud_courses',
                                                          child: Text(
                                                              'الدورات النشطة')),
                                                    ],
                                                    onChanged: (v) {
                                                      if (v != null) {
                                                        refresh(() =>
                                                            draftComponents[i]
                                                                ['source'] = v);
                                                      }
                                                    },
                                                  ),
                                                ],
                                                if (draftComponents[i]
                                                        ['type'] ==
                                                    'live_metric')
                                                  AcademyDropdownFormField<
                                                      String>(
                                                    isExpanded: true,
                                                    initialValue: HomeDynamicCards
                                                            .dataSources
                                                            .contains(
                                                                draftComponents[
                                                                        i]
                                                                    ['source'])
                                                        ? draftComponents[i]
                                                            ['source'] as String
                                                        : 'tasks_count',
                                                    decoration:
                                                        const InputDecoration(
                                                            labelText:
                                                                'مصدر البيانات المحلي'),
                                                    items: const [
                                                      DropdownMenuItem(
                                                          value: 'tasks_count',
                                                          child: Text(
                                                              'عدد مهام الطالب')),
                                                      DropdownMenuItem(
                                                          value:
                                                              'results_count',
                                                          child: Text(
                                                              'عدد نتائج الاختبارات')),
                                                      DropdownMenuItem(
                                                          value:
                                                              'completed_tasks',
                                                          child: Text(
                                                              'المهام المنجزة')),
                                                      DropdownMenuItem(
                                                          value:
                                                              'remaining_tasks',
                                                          child: Text(
                                                              'المهام المتبقية')),
                                                      DropdownMenuItem(
                                                          value:
                                                              'completion_rate',
                                                          child: Text(
                                                              'نسبة إنجاز المهام')),
                                                      DropdownMenuItem(
                                                          value:
                                                              'average_score',
                                                          child: Text(
                                                              'متوسط نتائج الاختبارات')),
                                                    ],
                                                    onChanged: (v) {
                                                      if (v != null) {
                                                        refresh(() =>
                                                            draftComponents[i]
                                                                ['source'] = v);
                                                      }
                                                    },
                                                  ),
                                                const SizedBox(height: 6),
                                                Text(
                                                    'حجم خط المكون: ${((draftComponents[i]['fontScale'] as num?)?.toDouble() ?? 1.0).toStringAsFixed(2)}×'),
                                                Slider(
                                                    min: 0.75,
                                                    max: 2,
                                                    divisions: 25,
                                                    value: ((draftComponents[i][
                                                                        'fontScale']
                                                                    as num?)
                                                                ?.toDouble() ??
                                                            1.0)
                                                        .clamp(0.75, 2.0),
                                                    onChanged: (v) => refresh(
                                                        () => draftComponents[i]
                                                            ['fontScale'] = v)),
                                                SwitchListTile(
                                                    dense: true,
                                                    title: const Text(
                                                        'لون مستقل لهذا المكون'),
                                                    value: draftComponents[i]
                                                            ['customAccent'] ==
                                                        true,
                                                    onChanged: (v) => refresh(
                                                        () => draftComponents[i]
                                                                [
                                                                'customAccent'] =
                                                            v)),
                                                if (draftComponents[i]
                                                        ['customAccent'] ==
                                                    true)
                                                  Wrap(spacing: 5, children: [
                                                    for (final hex in const [
                                                      '#FFFFFF',
                                                      '#202C46',
                                                      '#F5D68A',
                                                      '#67E8F9',
                                                      '#86EFAC',
                                                      '#FCA5A5',
                                                      '#C4B5FD',
                                                      '#111827'
                                                    ])
                                                      Tooltip(
                                                          message: hex,
                                                          child: InkWell(
                                                              onTap: () => refresh(() =>
                                                                  draftComponents[i]
                                                                          ['accentColor'] =
                                                                      hex),
                                                              child: Container(
                                                                  width: 32,
                                                                  height: 32,
                                                                  margin:
                                                                      const EdgeInsets.all(
                                                                          3),
                                                                  decoration: BoxDecoration(
                                                                      color: decode(
                                                                          hex),
                                                                      shape: BoxShape
                                                                          .circle,
                                                                      border: Border.all(
                                                                          width:
                                                                              draftComponents[i]['accentColor'] == hex ? 3 : 1,
                                                                          color: Theme.of(ctx).colorScheme.outline)))))
                                                  ]),
                                                if (draftComponents[i]
                                                        ['type'] ==
                                                    'live_chart')
                                                  const Text(
                                                      'يعرض أعداد المهام ونتائج الاختبارات المحلية؛ القيم ليست نسب إنجاز.'),
                                                if (draftComponents[i]
                                                        ['type'] ==
                                                    'progress')
                                                  Slider(
                                                      value: (draftComponents[i]
                                                              ['value'] as num)
                                                          .toDouble()
                                                          .clamp(0, 100),
                                                      max: 100,
                                                      divisions: 100,
                                                      label:
                                                          '${(draftComponents[i]['value'] as num).round()}%',
                                                      onChanged: (v) => refresh(
                                                          () => draftComponents[
                                                              i]['value'] = v)),
                                              ])))),
                                ]))),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: !HomeDynamicCards.validDateWindow(
                                          firstDate, lastDate) ||
                                      days.isEmpty ||
                                      title.text.trim().isEmpty ||
                                      (groupController.text.trim().isNotEmpty &&
                                          HomeDynamicCards.normalizeGroup(
                                                  groupController.text)
                                              .isEmpty)
                                  ? null
                                  : () => Navigator.pop(ctx, true),
                              child: const Text('حفظ'))
                        ],
                      ))));
      if (ok != true || !mounted || title.text.trim().isEmpty) return;
      final images =
          draftComponents.where((c) => c['type'] == 'image').toList();
      if (images.length > StudioCardMedia.maxCardImages ||
          images.any((c) => StudioCardMedia.decode(c['data']) == null)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('يسمح بصورة محلية واحدة صالحة لكل بطاقة.')));
        }
        return;
      }
      final entry = <String, dynamic>{
        'id': existing?['id'] ?? HomeDynamicCards.nextId(cards),
        'title': title.text.trim(), 'body': body.text.trim(), 'kind': kind,
        'visible': existing?['visible'] != false, 'width': width,
        'group': HomeDynamicCards.normalizeGroup(groupController.text),
        'favorite': favorite, 'locked': locked,
        // Editing card content must never reset independent device ranks.
        for (final key in HomeDynamicCards.deviceOrderKeys.values)
          key: existing?[key] ?? -1,
        'tabletSpan': tabletSpan, 'desktopSpan': desktopSpan,
        'minHeight': height,
        'phoneMinHeight': phoneHeight, 'tabletMinHeight': tabletHeight,
        'desktopMinHeight': desktopHeight,
        'startHour': startHour, 'endHour': endHour,
        'startMinute': startMinute, 'endMinute': endMinute,
        'firstDate': firstDate, 'lastDate': lastDate,
        'autoContrast': autoContrast,
        'context': cardContext, 'weekdays': days.toList()..sort(),
        'components': HomeDynamicCards.components(draftComponents),
        'componentLayout': componentLayout,
        'componentCanvasLayouts': componentCanvasLayouts,
        'padding': padding, 'opacity': opacity, 'alignment': alignment,
        'backgroundColor': backgroundColor, 'foregroundColor': foregroundColor,
        'gradientEndColor': gradientEndColor,
        'gradientStrength': gradientStrength,
        'gradientAngle': gradientAngle, 'cornerRadius': cornerRadius,
        'shadowStrength': shadowStrength
      };
      final index = cards.indexWhere((e) => e['id'] == entry['id']);
      if (index < 0) {
        cards.add(entry);
      } else {
        cards[index] = entry;
      }
      await _save({...prefs, 'dynamicCards': cards});
    } finally {
      title.dispose();
      body.dispose();
      groupController.dispose();
    }
  }

  Future<void> _createStudioVersion() async {
    if (busy || error != null) return;
    final controller = TextEditingController(
        text:
            'تصميم ${DateTime.now().year}-${DateTime.now().month}-${DateTime.now().day}');
    try {
      final name = await horizonShowDialog<String>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [controller],
              child: AlertDialog(
                  title: const Text('حفظ نقطة استعادة للتصميم'),
                  content: SizedBox(
                      width: 420,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text(
                            'تُحفظ إعدادات التصميم والبطاقات محليًا فقط. لا تشمل بيانات التعلم والاختبارات. حد أقصى خمس نسخ.'),
                        const SizedBox(height: 12),
                        TextField(
                            controller: controller,
                            maxLength: 48,
                            decoration: const InputDecoration(
                                labelText: 'اسم النسخة',
                                border: OutlineInputBorder())),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, controller.text),
                        child: const Text('حفظ نسخة')),
                  ])));
      if (name == null || !mounted) return;
      final versions = StudioDesignVersions.capture(
          prefs['studioVersions'], prefs, name, DateTime.now());
      await _save({...prefs, 'studioVersions': versions});
    } catch (e) {
      _studioMessage('تعذر إنشاء نسخة التصميم: ${describeError(e)}');
    } finally {
      controller.dispose();
    }
  }

  void _studioMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _restoreStudioVersion(String id) async {
    if (busy || error != null) return;
    try {
      final comparison =
          StudioDesignVersions.comparison(prefs['studioVersions'], id, prefs);
      final confirmed = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('استعادة نسخة سابقة؟'),
                  content: Text(
                      'سيتم استبدال ${comparison['changedSections']} مجموعة إعدادات تصميم.\n'
                      'البطاقات حاليًا: ${comparison['currentCards']} • في النسخة: ${comparison['savedCards']}.\n'
                      'المجموعات حاليًا: ${comparison['currentGroups']} • في النسخة: ${comparison['savedGroups']}.\n'
                      'لن تتغير بيانات الدراسة أو الاختبارات، وستبقى نقاط الاستعادة محفوظة. يمكنك التراجع عن هذه العملية داخل جلسة المحرر.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('استعادة التصميم')),
                  ]));
      if (confirmed != true || !mounted) return;
      final restored =
          StudioDesignVersions.restore(prefs['studioVersions'], id, prefs);
      await _save(restored);
    } catch (e) {
      _studioMessage('تعذرت الاستعادة: ${describeError(e)}');
    }
  }

  Future<void> _deleteStudioVersion(String id) async {
    if (busy || error != null) return;
    final confirmed = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('حذف نسخة الاستعادة؟'),
                content: const Text(
                    'سيُحذف هذا الإصدار المحفوظ محليًا، دون تعديل التصميم الحالي.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('حذف النسخة')),
                ]));
    if (confirmed == true && mounted) {
      await _save({
        ...prefs,
        'studioVersions':
            StudioDesignVersions.remove(prefs['studioVersions'], id)
      });
    }
  }

  Future<void> _installStudioCollection(String id) async {
    if (busy || error != null) return;
    final collection = StudioTemplateCollections.collections[id];
    if (collection == null) return;
    final total = StudioTemplateCollections.count(id);
    final confirm = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(collection['title'] as String),
                content: Text(
                    'ستُضاف $total بطاقات مترابطة داخل مجموعة جديدة:\n'
                    '${((collection['cards'] as List).map((row) => (row as List).first).join(' • '))}\n\n'
                    'لن تُحذف أي بطاقة سابقة ولن يتغير محتوى الدراسة. '
                    'يمكنك التراجع عن العملية في هذه الجلسة.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('إضافة مجموعة كاملة')),
                ]));
    if (confirm != true || !mounted) return;
    try {
      final cards =
          StudioTemplateCollections.install(prefs['dynamicCards'], id);
      await _updateDynamicCards(cards);
    } catch (e) {
      _studioMessage('لم تُضاف المجموعة: ${describeError(e)}');
    }
  }

  void _copyStudioComponents(Map<String, dynamic> entry) {
    try {
      final parts = StudioComponentTransfer.copy(entry);
      if (parts.isEmpty) {
        _studioMessage('هذه البطاقة لا تحتوي مكونات للنسخ.');
        return;
      }
      setState(() => _componentClipboard = parts);
      _studioMessage('تم نسخ ${parts.length} مكونات داخل جلسة الاستوديو.');
    } catch (e) {
      _studioMessage('تعذر نسخ المكونات: ${describeError(e)}');
    }
  }

  Future<void> _pasteStudioComponents(String targetId) async {
    if (busy || error != null) return;
    try {
      final cards = StudioComponentTransfer.append(
          prefs['dynamicCards'], targetId, _componentClipboard);
      await _updateDynamicCards(cards);
    } catch (e) {
      _studioMessage('لم تُلصق المكونات: ${describeError(e)}');
    }
  }

  Future<void> _compactStudioCanvas() async {
    if (busy || error != null) return;
    final device = dynamicOrderDevice;
    final accepted = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('إعادة ترتيب مساحة التصميم؟'),
                content: Text(
                    'سيُعاد توزيع البطاقات غير المقفلة لتقليل الفراغات في $device. '
                    'ستبقى البطاقات المقفلة في مواضعها، ولن تتغير تخطيطات الأجهزة الأخرى.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تنظيم المساحة')),
                ]));
    if (accepted != true || !mounted) return;
    try {
      final next = StudioCanvasOrganizer.compact(
          prefs['studioCanvasLayouts'], prefs['dynamicCards'], device);
      await _save({...prefs, 'studioCanvasLayouts': next});
    } catch (e) {
      _studioMessage('تعذر تنظيم المساحة: ${describeError(e)}');
    }
  }

  Future<void> _updateDynamicCards(List<Map<String, dynamic>> cards) async {
    await _save({...prefs, 'dynamicCards': cards});
  }

  Future<void> _changeCanvas(String id,
      {int dx = 0, int dy = 0, int dw = 0, int dh = 0}) async {
    final current = prefs['studioCanvasLayouts'];
    final updated = StudioFreeCanvas.change(
        current, prefs['dynamicCards'], dynamicOrderDevice, id,
        dx: dx, dy: dy, dw: dw, dh: dh);
    if (jsonEncode(updated) !=
        jsonEncode(StudioFreeCanvas.normalize(current))) {
      await _save({...prefs, 'studioCanvasLayouts': updated});
    }
  }

  Future<void> _bulkDynamicVisibility(bool visible) async {
    final cards = HomeDynamicCards.normalize(prefs['dynamicCards']);
    if (cards.isEmpty) return;
    await _updateDynamicCards(
        HomeDynamicCards.setAllVisibility(cards, visible));
  }

  Future<void> _applyDynamicProfile(String profile) async {
    if (busy || error != null) return;
    final cards = HomeDynamicCards.normalize(prefs['dynamicCards']);
    if (cards.isEmpty) return;
    await _updateDynamicCards(
        HomeDynamicCards.applyDevicePreset(cards, profile));
  }

  /// Save the device-only layout rank through the same compare-and-set/undo
  /// boundary used by edits, bulk actions, and design imports.
  Future<void> _reorderDynamicForDevice(int fromIndex, int toIndex) async {
    if (busy || error != null) return;
    final cards = HomeDynamicCards.normalize(prefs['dynamicCards']);
    final ordered = HomeDynamicCards.orderedCards(cards, dynamicOrderDevice);
    if (fromIndex < 0 ||
        toIndex < 0 ||
        fromIndex >= ordered.length ||
        toIndex >= ordered.length ||
        fromIndex == toIndex) {
      return;
    }
    if (ordered[fromIndex]['locked'] == true ||
        ordered[toIndex]['locked'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('ترتيب البطاقة المقفلة ثابت؛ افتح قفلها أولًا.')));
      return;
    }
    await _updateDynamicCards(HomeDynamicCards.reorderForDevice(
        cards, dynamicOrderDevice, fromIndex, toIndex));
  }

  Future<void> _renameDynamicGroup() async {
    if (dynamicGroup == 'all' || busy || error != null) return;
    final currentGroup = dynamicGroup;
    final controller = TextEditingController(text: currentGroup);
    try {
      final confirmed = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [controller],
              child: AlertDialog(
                title: const Text('تعديل اسم المجموعة'),
                content: TextField(
                    controller: controller,
                    maxLength: 32,
                    decoration: const InputDecoration(
                        labelText: 'اسم المجموعة الجديد',
                        helperText:
                            'ترك الحقل فارغًا ينقل بطاقات المجموعة إلى بدون مجموعة.')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('حفظ'))
                ],
              )));
      if (confirmed != true || !mounted) return;
      final newGroup = HomeDynamicCards.normalizeGroup(controller.text);
      if (controller.text.trim().isNotEmpty && newGroup.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('اسم المجموعة غير صالح. لم تُعدل البطاقات.')));
        return;
      }
      final updated = HomeDynamicCards.updateGroup(
          prefs['dynamicCards'], newGroup,
          fromGroup: currentGroup);
      if (await _save({...prefs, 'dynamicCards': updated}) && mounted) {
        setState(() => dynamicGroup = newGroup.isEmpty ? 'all' : newGroup);
      }
    } finally {
      controller.dispose();
    }
  }

  Future<void> _groupOperation(String action) async {
    if (dynamicGroup == 'all' || busy || error != null) return;
    if (action == 'rename') {
      await _renameDynamicGroup();
      return;
    }
    final cards = prefs['dynamicCards'];
    final group = dynamicGroup;
    final updated = switch (action) {
      'favorite' => HomeDynamicCards.setGroupFavorite(cards, group, true),
      'unfavorite' => HomeDynamicCards.setGroupFavorite(cards, group, false),
      'show' => HomeDynamicCards.setGroupVisibility(cards, group, true),
      'hide' => HomeDynamicCards.setGroupVisibility(cards, group, false),
      _ => HomeDynamicCards.normalize(cards),
    };
    await _updateDynamicCards(updated);
  }

  Future<void> _repairStudioContrast() async {
    if (busy || error != null) return;
    final before = HomeDynamicCards.normalize(prefs['dynamicCards']);
    final affected = before.where((card) => card['locked'] != true).length;
    if (affected == 0) return;
    final confirmed = await horizonShowDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
                title: const Text('تصحيح ألوان البطاقات؟'),
                content: Text(
                    'سيتم تحسين تباين $affected بطاقة غير مقفلة ومكوناتها. '
                    'لن تتغير البطاقات المقفلة. تستطيع التراجع من الاستوديو.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: const Text('تنفيذ الإصلاح'))
                ]));
    if (confirmed != true || !mounted) return;
    final updated = StudioDesignDiagnostics.repairContrast(before);
    await _save({...prefs, 'dynamicCards': updated});
  }

  Future<void> _applyStudioBulkPolicy(String operation) async {
    if (busy || error != null) return;
    final plan = StudioBulkPolicy.prepare(prefs['dynamicCards'], operation,
        group: dynamicGroup);
    if (plan.changed == 0) {
      _studioMessage('لا توجد بطاقات قابلة للتغيير بهذه السياسة.');
      return;
    }
    final confirmed = await horizonShowDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
                title: Text(StudioBulkPolicy.operations[operation]!),
                content: Text(
                    'معاينة قبل التنفيذ: ${plan.changed} بطاقة ستتغير من ${plan.eligible} بطاقة قابلة للتعديل. '
                    'سيتم تجاوز ${plan.lockedSkipped} بطاقة مقفلة. يمكنك التراجع عن العملية بعد الحفظ.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: const Text('اعتماد الدفعة'))
                ]));
    if (confirmed == true && mounted) await _updateDynamicCards(plan.after);
  }

  Future<String?> _requestBackupPassword({required bool upload}) async {
    final controller = TextEditingController();
    try {
      return await horizonShowDialog<String>(
          context: context,
          builder: (dialog) => DiscardChangesGuard(
              controllers: [controller],
              child: AlertDialog(
                  title: Text(upload
                      ? 'تشفير نسخة تصميم سحابية'
                      : 'فك تشفير نسخة سحابية'),
                  content: SizedBox(
                      width: 400,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text(
                            'كلمة سر مستقلة للنسخة (12 حرفًا على الأقل). لا تُرفع إلى السحابة، ولا يمكن استعادة النسخة دونها.'),
                        const SizedBox(height: 10),
                        TextField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.short)
                            ],
                            controller: controller,
                            obscureText: true,
                            enableSuggestions: false,
                            autocorrect: false,
                            decoration: const InputDecoration(
                                labelText: 'كلمة سر النسخة المشفرة'))
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialog),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(dialog, controller.text),
                        child: Text(upload
                            ? 'متابعة تشفير النسخة'
                            : 'متابعة فك التشفير'))
                  ])));
    } finally {
      controller.dispose();
    }
  }

  /// An opt-in synchronization session. The passphrase stays in memory only
  /// for this operation. No background password storage or last-writer-wins.
  Future<void> _syncCloudDesignSafely() async {
    if (busy || error != null) return;
    final uid = widget.store.activeAccount;
    if (uid == null) {
      _studioMessage('يلزم حساب موثّق.');
      return;
    }
    final reviewedRaw = _expectedRaw;
    bool unchanged() =>
        mounted &&
        widget.store.activeAccount == uid &&
        _expectedRaw == reviewedRaw &&
        widget.store.read(HomeHub.settingsKey) == reviewedRaw;
    final password = await _requestBackupPassword(upload: false);
    if (password == null || !unchanged()) return;
    if (password.length < 12 || password.length > 128) {
      _studioMessage('كلمة سر النسخة من 12 إلى 128 حرفًا.');
      return;
    }
    try {
      setState(() => busy = true);
      final cloud = StudioEncryptedDesignBackup();
      if (cloud.accountUid != uid || !unchanged()) return;
      final snapshot = await cloud.downloadSnapshot(password);
      final local = StudioDesignVersions.extract(prefs);
      if (local.isEmpty) throw const FormatException('لا يوجد تصميم محلي.');
      final currentAnchor = StudioDesignSync.anchor(prefs['studioSyncAnchor']);
      if (currentAnchor != null &&
          currentAnchor['ownerUid'] != cloud.accountUid) {
        _studioMessage(
            'رفض مزامنة تصميم مرتبط بحساب مختلف. استخدم حسابك الأصلي أو مراجعة النسخة يدويًا.');
        return;
      }
      if (snapshot == null && currentAnchor != null) {
        _studioMessage(
            'اختفت النسخة السحابية منذ آخر مزامنة. لن تُنشأ نسخة جديدة تلقائيًا. راجع النسخ يدويًا.');
        return;
      }
      if (snapshot == null) {
        if (!unchanged()) return;
        setState(() => busy = false);
        if (!mounted) return;
        final approved = await horizonShowDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text('إنشاء أول نقطة مزامنة مشفرة'),
                    content: const Text(
                        'لا توجد نسخة سحابية. سيُرفع التصميم الحالي فقط، '
                        'مع تشفيره. لن تُرسل كلمة السر ولا بيانات الدراسة أو الوسائط.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('تأكيد الإنشاء'))
                    ]));
        if (approved != true || !unchanged()) return;
        setState(() => busy = true);
        final encoded = StudioDesignTransfer.encode(local);
        await cloud.upload(encoded, password, expectedRevision: 0);
        if (!unchanged()) return;
        setState(() => busy = false);
        final saved = await _save({
          ...prefs,
          'studioSyncAnchor': StudioDesignSync.saveAnchor(1, encoded,
              ownerUid: cloud.accountUid)
        }, track: false, expectedAccount: uid);
        _studioMessage(saved
            ? 'أُنشئت نقطة المزامنة المشفرة رقم 1.'
            : 'تم الرفع، لكن تعذر حفظ مرجع المزامنة محليًا؛ راجع النسخة قبل المحاولة مجددًا.');
        return;
      }
      final remote = StudioDesignTransfer.decode(snapshot.designJson);
      Map<String, dynamic> merged;
      var localChanges = 0;
      var remoteChanges = 0;
      if (currentAnchor == null) {
        final normalizedRemote = StudioDesignVersions.extract(
            StudioDesignTransfer.apply(prefs, remote, mode: 'replace'));
        if (jsonEncode(normalizedRemote) != jsonEncode(local)) {
          _studioMessage('لا توجد نقطة مرجعية مشتركة على هذا الجهاز. '
              'المزامنة الآلية ممنوعة لتجنب استبدال تغييراتك؛ استخدم مراجعة واستعادة النسخة يدويًا.');
          return;
        }
        merged = local;
      } else {
        if (snapshot.revision < (currentAnchor['revision'] as int)) {
          throw StateError('رقم النسخة السحابية تراجع عن آخر إصدار معروف.');
        }
        final base =
            StudioDesignTransfer.decode(currentAnchor['design'] as String);
        final result = StudioDesignSync.merge(
            baseline: base, local: local, remote: remote);
        if (!result.safeToApply) {
          _studioMessage(
              'أُوقفت المزامنة بأمان: ${result.conflicts.length} تعارض. '
              'لم تُحذف أي بطاقة. استخدم استعادة النسخة بعد مراجعة الفروق.');
          return;
        }
        merged = result.settings;
        localChanges = result.localChanges;
        remoteChanges = result.remoteChanges;
      }
      final next = StudioDesignTransfer.apply(prefs, merged, mode: 'replace');
      final canonical =
          StudioDesignTransfer.encode(StudioDesignVersions.extract(next));
      final needsUpload =
          canonical != snapshot.designJson || snapshot.revision == 0;
      if (!unchanged()) return;
      setState(() => busy = false);
      if (!mounted) return;
      final approved = await horizonShowDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
                  title: const Text('معاينة مزامنة آمنة دون تعارض'),
                  content: Text('نسخة السحابة: ${snapshot.revision}. '
                      'التغييرات المحلية: $localChanges • البعيدة: $remoteChanges. '
                      '${needsUpload ? 'ستُرفع نتيجة الدمج المشفرة.' : 'النسخة السحابية لا تحتاج تحديثًا.'} '
                      'المزامنة لا تستبدل مهام الدراسة ولا نتائج الاختبارات. '
                      'إذا تغير إصدار السحابة خلال التنفيذ ستُرفض الكتابة.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialog, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(dialog, true),
                        child: const Text('اعتماد المزامنة'))
                  ]));
      if (approved != true || !unchanged()) return;
      setState(() => busy = true);
      if (needsUpload) {
        await cloud.upload(canonical, password,
            expectedRevision: snapshot.revision);
      } else if (await cloud.inspectRevision() != snapshot.revision) {
        throw StateError('تغيّر إصدار السحابة أثناء المراجعة.');
      }
      if (!unchanged()) return;
      setState(() => busy = false);
      final nextRevision = snapshot.revision + (needsUpload ? 1 : 0);
      final saved = await _save({
        ...next,
        'studioSyncAnchor': StudioDesignSync.saveAnchor(nextRevision, canonical,
            ownerUid: cloud.accountUid)
      }, expectedAccount: uid);
      _studioMessage(saved
          ? 'نجحت مزامنة التصميم المشفر دون تعارض.'
          : 'تمت عملية السحابة، لكن الحفظ المحلي لم يكتمل؛ يجب مراجعة الإصدار قبل التكرار.');
    } catch (_) {
      _studioMessage('توقفت المزامنة بأمان: تعذر التحقق من النسخة أو الاتصال '
          'أو تغيّر إصدار السحابة. لا تُحذف بيانات التصميم المحلي.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _cloudDesignBackup({required bool upload}) async {
    if (busy || error != null) return;
    final uid = widget.store.activeAccount;
    if (uid == null) {
      _studioMessage('يلزم حساب موثّق.');
      return;
    }
    final reviewedRaw = _expectedRaw;
    bool unchanged() =>
        mounted &&
        widget.store.activeAccount == uid &&
        _expectedRaw == reviewedRaw &&
        widget.store.read(HomeHub.settingsKey) == reviewedRaw;
    final password = await _requestBackupPassword(upload: upload);
    if (password == null || !unchanged()) return;
    if (password.length < 12 || password.length > 128) {
      _studioMessage('كلمة سر النسخة من 12 إلى 128 حرفًا.');
      return;
    }
    try {
      setState(() => busy = true);
      final cloud = StudioEncryptedDesignBackup();
      if (cloud.accountUid != uid || !unchanged()) return;
      if (upload) {
        final content = StudioDesignTransfer.encode(prefs);
        final inspected = await cloud.downloadSnapshot(password);
        final revision = inspected?.revision ?? 0;
        final synced = StudioDesignSync.anchor(prefs['studioSyncAnchor']);
        if (synced != null && synced['ownerUid'] != cloud.accountUid) {
          _studioMessage('تم رفض رفع تصميم مرتبط بحساب آخر.');
          return;
        }
        // Never let a direct upload silently replace a version that another
        // device changed or an existing cloud backup unknown to this device.
        if ((synced == null && inspected != null) ||
            (synced != null && synced['revision'] != revision)) {
          _studioMessage(
              'توجد نسخة سحابية مختلفة. فُرضت المزامنة الآمنة أولًا؛ '
              'لن تُستبدل تغييرات الجهاز الآخر بالرفع المباشر.');
          return;
        }
        if (!unchanged()) return;
        setState(() => busy = false);
        if (!mounted) return;
        final approved = await horizonShowDialog<bool>(
            context: context,
            builder: (dialog) => AlertDialog(
                    title: const Text('النسخ المشفر مع حماية تعارض الأجهزة'),
                    content: Text(revision == 0
                        ? 'لا توجد نسخة حديثة أو هذه نسخة قديمة. سيتم إنشاء الإصدار 1.'
                        : 'الإصدار الحالي على السحابة: $revision. سيتم إنشاء الإصدار ${revision + 1}. '
                            'إذا عدّل جهاز آخر النسخة أثناء العملية فسيرفض الحفظ بدل استبداله بصمت.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(dialog, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(dialog, true),
                          child: const Text('تأكيد رفع النسخة المشفرة'))
                    ]));
        if (approved != true || !unchanged()) return;
        setState(() => busy = true);
        await cloud.upload(content, password, expectedRevision: revision);
        if (!unchanged()) return;
        setState(() => busy = false);
        final stored = await _save({
          ...prefs,
          'studioSyncAnchor': StudioDesignSync.saveAnchor(revision + 1, content,
              ownerUid: cloud.accountUid)
        }, track: false, expectedAccount: uid);
        _studioMessage(stored
            ? 'حُفظت نسخة مشفرة برقم إصدار ${revision + 1} مع مرجع محلي.'
            : 'حُفظت السحابة، لكن مرجع المزامنة المحلي لم يُحفظ.');
      } else {
        final snapshot = await cloud.downloadSnapshot(password);
        final plaintext = snapshot?.designJson;
        if (plaintext == null) {
          _studioMessage('لم يُعثر على نسخة تصميم سحابية.');
          return;
        }
        final incoming = StudioDesignTransfer.decode(plaintext);
        if (!unchanged()) return;
        final preview = StudioDesignTransfer.preview(prefs, incoming);
        // No local write before explicit confirmation; the import validator
        // prevents cloud content from replacing academic records.
        setState(() => busy = false);
        final canAppend = (preview['incomingCards'] as int) > 0 &&
            (preview['incomingCards'] as int) +
                    (preview['currentCards'] as int) <=
                HomeDynamicCards.maxCards;
        if (!mounted) return;
        final restoreMode = await horizonShowDialog<String>(
            context: context,
            builder: (dialog) => AlertDialog(
                    title: const Text('مراجعة استعادة نسخة مشفرة'),
                    content: Text(
                        'البطاقات المستوردة: ${preview['incomingCards']} • البطاقات الحالية: ${preview['currentCards']} • '
                        'أقسام التصميم المتغيرة: ${preview['changedSettings']}. '
                        'اختر استبدال إعدادات التصميم أو إضافة البطاقات بمعرفات جديدة. '
                        'لن تُستبدل المهام أو نتائج الاختبارات بأي من الخيارين.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(dialog),
                          child: const Text('إلغاء')),
                      OutlinedButton(
                          onPressed: canAppend
                              ? () => Navigator.pop(dialog, 'append')
                              : null,
                          child: const Text('إضافة البطاقات فقط')),
                      FilledButton(
                          onPressed: () => Navigator.pop(dialog, 'replace'),
                          child: const Text('استبدال التصميم')),
                    ]));
        if (restoreMode != null && unchanged()) {
          final next =
              StudioDesignTransfer.apply(prefs, incoming, mode: restoreMode);
          await _save({
            ...next,
            'studioSyncAnchor': StudioDesignSync.saveAnchor(
                snapshot!.revision, plaintext,
                ownerUid: cloud.accountUid)
          }, expectedAccount: uid);
        }
      }
    } catch (_) {
      _studioMessage(
          'تعذرت العملية. تحقق من الاتصال والصلاحيات وكلمة السر وسعة النسخة. لم يُستبدل التصميم المحلي.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _loadRemoteMedia() async {
    if (_remoteLoading) return;
    setState(() => _remoteLoading = true);
    try {
      final items = await StudioRemoteMedia().list();
      if (mounted) setState(() => _remoteMedia = items);
    } catch (_) {
      _studioMessage(
          'لم تُقرأ الوسائط السحابية؛ تحقق من Firebase وتوثيق البريد والاتصال.');
    } finally {
      if (mounted) setState(() => _remoteLoading = false);
    }
  }

  Future<void> _uploadRemoteMedia() async {
    if (busy || error != null || _remoteLoading) return;
    try {
      final picked = await FilePicker.platform
          .pickFiles(type: FileType.any, withData: true, withReadStream: true);
      if (picked == null || picked.files.isEmpty) return;
      final file = picked.files.single;
      if (file.size < 12 || file.size > StudioRemoteMedia.maxBytes) {
        _studioMessage('الملف أكبر من 30 ميجابايت أو صغير وغير صالح.');
        return;
      }
      final builder = BytesBuilder(copy: false);
      if (file.readStream != null) {
        await for (final chunk in file.readStream!) {
          if (builder.length + chunk.length > StudioRemoteMedia.maxBytes) {
            throw const FormatException('الملف أكبر من الحد الآمن');
          }
          builder.add(chunk);
        }
      } else if (file.bytes != null) {
        builder.add(file.bytes!);
      } else {
        throw const FormatException('تعذر قراءة الملف من النظام');
      }
      if (builder.length != file.size) {
        throw const FormatException('لم يكتمل استيراد الملف');
      }
      setState(() => _remoteLoading = true);
      await StudioRemoteMedia().upload(file.name, builder.takeBytes());
      if (mounted) {
        setState(() => _remoteLoading = false);
        _studioMessage('رُفع الملف إلى مساحة الحساب السحابية الخاصة.');
        await _loadRemoteMedia();
      }
    } catch (_) {
      _studioMessage(
          'فشل الرفع؛ تحقق من التخزين السحابي والقواعد والصيغة والاتصال.');
    } finally {
      if (mounted) setState(() => _remoteLoading = false);
    }
  }

  Future<void> _deleteRemoteMedia(StudioRemoteMediaItem item) async {
    final linked = HomeDynamicCards.normalize(prefs['dynamicCards'])
        .expand((card) => HomeDynamicCards.components(card['components']))
        .where((component) => component['assetId'] == item.id)
        .length;
    final confirmed = await horizonShowDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
                title: const Text('حذف وسيط سحابي؟'),
                content: Text(
                    'سيُحذف ${item.name} نهائيًا. عدد المكونات المرتبطة به: $linked. '
                    'ستتوقف تلك المكونات عن التشغيل حتى اختيار وسيط آخر.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: const Text('حذف الوسيط'))
                ]));
    if (confirmed != true || !mounted) return;
    try {
      await StudioRemoteMedia().remove(item.id);
      await _loadRemoteMedia();
    } catch (_) {
      _studioMessage('تعذر الحذف؛ تحقق من صلاحية الحساب والاتصال.');
    }
  }

  Future<StudioRemoteMediaItem?> _chooseRemoteMedia() async {
    try {
      final items = await StudioRemoteMedia().list();
      if (!mounted || items.isEmpty) {
        _studioMessage(
            'لا توجد وسائط سحابية؛ ارفع ملفًا من قسم الوسائط أولًا.');
        return null;
      }
      final selected = await horizonShowDialog<String>(
          context: context,
          builder: (dialog) => AlertDialog(
                  title: const Text('ربط وسيط سحابي بالمكوّن'),
                  content: SizedBox(
                      width: 430,
                      height: 360,
                      child: ListView(children: [
                        for (final item in items)
                          ListTile(
                              leading: Icon(item.mime.startsWith('video/')
                                  ? Icons.movie_outlined
                                  : item.mime.startsWith('audio/')
                                      ? Icons.audiotrack_outlined
                                      : item.mime.startsWith('image/')
                                          ? Icons.image_outlined
                                          : Icons.picture_as_pdf_outlined),
                              title: Text(item.name),
                              subtitle: Text(
                                  '${item.mime} • ${(item.bytes / 1024 / 1024).toStringAsFixed(1)} MB'),
                              onTap: () => Navigator.pop(dialog, item.id)),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialog),
                        child: const Text('إلغاء'))
                  ]));
      if (selected == null) return null;
      for (final item in items) {
        if (item.id == selected) return item;
      }
    } catch (_) {
      _studioMessage('تعذر جلب قائمة الوسائط السحابية.');
    }
    return null;
  }

  List<Map<String, dynamic>> _mediaListing() {
    try {
      return StudioMediaLibrary(widget.store).listing();
    } catch (_) {
      return [];
    }
  }

  Future<void> _importMediaIntoLibrary() async {
    if (busy || error != null) return;
    try {
      final picked = await FilePicker.platform
          .pickFiles(type: FileType.any, withData: false, withReadStream: true);
      if (picked == null || picked.files.isEmpty) return;
      final file = picked.files.single;
      if (file.size > StudioMediaLibrary.maxFileBytes ||
          file.readStream == null) {
        _studioMessage(
            'الملف غير متاح أو أكبر من 1 ميجابايت. لا تُخزن ملفات كبيرة داخل Hive.');
        return;
      }
      final buffer = BytesBuilder(copy: false);
      await for (final chunk in file.readStream!) {
        if (buffer.length + chunk.length > StudioMediaLibrary.maxFileBytes) {
          throw const FormatException('تجاوز حد الاستيراد');
        }
        buffer.add(chunk);
      }
      await StudioMediaLibrary(widget.store).add(file.name, buffer.takeBytes());
      if (mounted) setState(() {});
      _studioMessage(
          'أُضيف الملف إلى المكتبة المحلية المحدودة بعد فحص نوعه وبصمته.');
    } catch (_) {
      _studioMessage(
          'تعذر إضافة الوسيط: نوع أو محتوى أو مساحة تخزين غير معتمدة.');
    }
  }

  Future<void> _deleteMediaFromLibrary(Map<String, dynamic> asset) async {
    final confirm = await horizonShowDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
                title: const Text('حذف الوسيط المحلي؟'),
                content: Text(
                    'هل تريد حذف ${asset['name']} نهائيًا من مكتبة هذا الجهاز؟'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: const Text('حذف الوسيط'))
                ]));
    if (confirm != true) return;
    try {
      await StudioMediaLibrary(widget.store).remove(asset['id'] as String);
      if (mounted) setState(() {});
    } catch (_) {
      _studioMessage('تعذر حذف الوسيط؛ ربما تغيّرت المكتبة.');
    }
  }

  Future<void> _previewMediaFromLibrary(Map<String, dynamic> asset) async {
    if (!(asset['mime'] as String).startsWith('image/')) {
      _studioMessage(
          'هذا الملف محفوظ محليًا؛ مشغل الوسائط الكبيرة لم يُدمج بعد.');
      return;
    }
    try {
      final bytes = await StudioMediaLibrary(widget.store)
          .readVerified(asset['id'] as String);
      if (!mounted) return;
      await horizonShowDialog<void>(
          context: context,
          builder: (dialog) => AlertDialog(
                  title: Text(asset['name'] as String),
                  content: SizedBox(
                      width: 480,
                      height: 340,
                      child: Image.memory(bytes, fit: BoxFit.contain)),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialog),
                        child: const Text('إغلاق'))
                  ]));
    } catch (_) {
      _studioMessage('تعذرت المعاينة؛ الملف تالف أو غير متاح.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = HomeLayout.normalize(prefs['layoutCards']);
    final hidden = HomeLayout.ids.where((id) => !visible.contains(id)).toList();
    return Scaffold(
        appBar:
            AcademyAppBar(title: const Text('مصمم الصفحة الرئيسية'), actions: [
          IconButton(
              tooltip: 'تراجع عن آخر تعديل',
              icon: const Icon(Icons.undo_rounded),
              onPressed: busy || undoHistory.isEmpty ? null : _undo),
          IconButton(
              tooltip: 'إعادة التعديل',
              icon: const Icon(Icons.redo_rounded),
              onPressed: busy || redoHistory.isEmpty ? null : _redo),
        ]),
        body: HorizonListView
            .children(padding: const EdgeInsets.all(18), children: [
          if (error != null)
            HorizonNotice(
                icon: Icons.warning_amber, title: error!, isError: true),
          Builder(builder: (context) {
            final findings = StudioDesignDiagnostics.inspect(
                prefs['dynamicCards'], prefs['studioCanvasLayouts']);
            final errors =
                findings.where((finding) => finding.level == 'error').length;
            return ExpansionTile(
              key: const PageStorageKey('studio_design_diagnostics'),
              leading: const Icon(Icons.fact_check_outlined),
              title: const Text('فحص سلامة التصميم وإمكانية الوصول'),
              subtitle: Text(
                  'فحص محلي: ${findings.length} تنبيه • $errors خلل في البيانات — ليس اختبار Flutter'),
              children: [
                const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                        'فحص فوري للتباين والأوصاف الصوتية والوسائط والمواضع. '
                        'لا يمثل اعتمادًا إنتاجيًا أو فحصًا آليًا لواجهة الجهاز.')),
                HorizonFlow(spacing: 8, children: [
                  OutlinedButton.icon(
                      icon: const Icon(Icons.contrast_outlined),
                      onPressed:
                          busy || error != null ? null : _repairStudioContrast,
                      label: const Text('تصحيح التباين للبطاقات غير المقفلة')),
                  OutlinedButton.icon(
                      icon: const Icon(Icons.copy_all_outlined),
                      label: const Text('نسخ نتائج الفحص دون محتوى خاص'),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(
                            text: jsonEncode(StudioDesignDiagnostics.summary(
                                prefs['dynamicCards'],
                                prefs['studioCanvasLayouts']))));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('تم نسخ تقرير الفحص المحلي.')));
                        }
                      }),
                ]),
                if (findings.isEmpty)
                  const ListTile(
                      leading: Icon(Icons.check_circle_outline),
                      title: Text(
                          'لم تظهر تنبيهات ضمن قواعد الفحص المحلية. يلزم اختبار تشغيل فعلي.')),
                for (final finding in findings.take(35))
                  ListTile(
                    dense: true,
                    leading: Icon(finding.level == 'error'
                        ? Icons.error_outline
                        : Icons.warning_amber_outlined),
                    title: Text(finding.title),
                    subtitle: Text(
                        '${finding.code}${finding.cardId.isEmpty ? '' : ' • ${finding.cardId}'} — ${finding.advice}'),
                  ),
                if (findings.length > 35)
                  const ListTile(
                      title: Text('يوجد مزيد من النتائج في التقرير المنسوخ.')),
              ],
            );
          }),
          ExpansionTile(
            key: const PageStorageKey('studio_bulk_policies_v573'),
            leading: const Icon(Icons.auto_awesome_motion_outlined),
            title: const Text('مركز حوكمة التصميم والتعديل الجماعي'),
            subtitle: Text(
                '4 سياسات • معاينة حجم التأثير قبل الحفظ • حماية المقفلة • التراجع متاح'),
            children: [
              const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                      'هذه السياسات محلية ولا تمنح أي صلاحيات أمنية. اختر مجموعة في مرشح البطاقات لتطبيق السياسة عليها فقط، أو الجميع.')),
              HorizonFlow(spacing: 8, runSpacing: 8, children: [
                for (final operation in StudioBulkPolicy.operations.entries)
                  OutlinedButton.icon(
                      onPressed: busy || error != null
                          ? null
                          : () => _applyStudioBulkPolicy(operation.key),
                      icon: const Icon(Icons.fact_check_outlined),
                      label: Text(operation.value)),
              ]),
              const SizedBox(height: 8),
            ],
          ),
          ExpansionTile(
            key: const PageStorageKey('studio_version_portfolio_v572'),
            leading: const Icon(Icons.history_toggle_off_outlined),
            title: const Text('مركز نسخ التصميم واستعادة الإصدارات'),
            subtitle: Text(
                '${StudioDesignVersions.normalize(prefs['studioVersions']).length}/${StudioDesignVersions.maxVersions} نسخ محلية دائمة • استعادة بمراجعة الفروق'),
            children: [
              const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                      'احفظ نسخة مستقلة من تصميم البطاقات والتخطيطات. تبقى بعد إغلاق التطبيق طالما بقي التخزين المحلي سليمًا. لا تعتبر النسخ المحلية بديلًا عن نسخة خارج الجهاز.')),
              FilledButton.tonalIcon(
                  onPressed:
                      busy || error != null ? null : _createStudioVersion,
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('حفظ نقطة استعادة جديدة')),
              if (StudioDesignVersions.normalize(prefs['studioVersions'])
                  .isEmpty)
                const ListTile(title: Text('لم تحفظ أي نسخة بعد.')),
              for (final version
                  in StudioDesignVersions.normalize(prefs['studioVersions'])
                      .reversed)
                ListTile(
                    dense: true,
                    leading: const Icon(Icons.inventory_2_outlined),
                    title: Text(version['name'].toString()),
                    subtitle: Text(version['createdAt'].toString()),
                    trailing: PopupMenuButton<String>(
                        tooltip: 'إدارة نسخة التصميم',
                        enabled: !busy && error == null,
                        onSelected: (action) {
                          final id = version['id'] as String;
                          if (action == 'restore') _restoreStudioVersion(id);
                          if (action == 'delete') _deleteStudioVersion(id);
                        },
                        itemBuilder: (_) => const [
                              PopupMenuItem(
                                  value: 'restore',
                                  child: Text('مقارنة واستعادة')),
                              PopupMenuItem(
                                  value: 'delete', child: Text('حذف النسخة')),
                            ])),
            ],
          ),
          ExpansionTile(
            key: const PageStorageKey('studio_encrypted_cloud_backup_v574'),
            leading: const Icon(Icons.lock_outline),
            title: const Text('النسخ السحابي المشفر لتصميم الاستوديو'),
            subtitle: const Text(
                'AES-256-GCM • دمج آمن بثلاثة اتجاهات • تعارضات تُراجع يدويًا • لا مزامنة خلفية'),
            children: [
              const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                      'تتطلب حساب Firebase ببريد مؤكد وقواعد Firestore المنشورة. '
                      'يُحتفظ بنسخة واحدة مشفرة لكل حساب؛ الاستعادة تتطلب نفس كلمة السر. '
                      'لا تشمل هذه النسخة بيانات الدراسة ولا الوسائط الأكبر من حد مستند Firestore.')),
              HorizonFlow(spacing: 8, runSpacing: 8, children: [
                OutlinedButton.icon(
                    icon: const Icon(Icons.cloud_upload_outlined),
                    onPressed: busy || error != null
                        ? null
                        : () => _cloudDesignBackup(upload: true),
                    label: const Text('حفظ نسخة مشفرة')),
                OutlinedButton.icon(
                    icon: const Icon(Icons.cloud_download_outlined),
                    onPressed: busy || error != null
                        ? null
                        : () => _cloudDesignBackup(upload: false),
                    label: const Text('مراجعة واستعادة النسخة')),
                FilledButton.tonalIcon(
                    icon: const Icon(Icons.sync_lock_outlined),
                    onPressed:
                        busy || error != null ? null : _syncCloudDesignSafely,
                    label: const Text('فحص ودمج المزامنة الآمنة')),
              ]),
              const SizedBox(height: 10),
            ],
          ),
          ExpansionTile(
            key: const PageStorageKey('studio_media_library_v574'),
            leading: const Icon(Icons.perm_media_outlined),
            title: const Text('مكتبة وسائط الاستوديو المحلية'),
            subtitle: Text(
                '${_mediaListing().length}/${StudioMediaLibrary.maxCount} ملفات • فحص التوقيع والبصمة • حفظ دون إنترنت'),
            children: [
              const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                      'يدعم حاليًا صور PNG/JPEG وPDF وMP3/WAV وMP4 بحجم أقصاه 1 ميجابايت للملف و6 ميجابايت إجماليًا. '
                      'هذا مخزن محلي محدود، وليس بعد خدمة بث أو تخزينًا سحابيًا للملفات الكبيرة. لا تُصدَّر وسائط المكتبة مع نسخة التصميم.')),
              FilledButton.tonalIcon(
                  onPressed:
                      busy || error != null ? null : _importMediaIntoLibrary,
                  icon: const Icon(Icons.upload_file_outlined),
                  label: const Text('استيراد ملف إلى المكتبة')),
              for (final asset in _mediaListing())
                ListTile(
                    title: Text(asset['name'] as String),
                    subtitle: Text(
                        '${asset['mime']} • ${asset['size']} بايت • بصمة SHA-256'),
                    leading: const Icon(Icons.insert_drive_file_outlined),
                    onTap: () => _previewMediaFromLibrary(asset),
                    trailing: IconButton(
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'حذف الوسيط',
                        onPressed: busy
                            ? null
                            : () => _deleteMediaFromLibrary(asset))),
              const SizedBox(height: 8),
            ],
          ),
          ExpansionTile(
            key: const PageStorageKey('studio_cloud_media_v575'),
            leading: const Icon(Icons.cloud_queue_outlined),
            title: const Text(
                'مكتبة الوسائط السحابية • تشغيل فيديو وصوت داخل البطاقات'),
            subtitle: const Text(
                'تخزين خارج Hive • صورة، MP3، WAV، MP4، PDF • حتى 30MB للملف'),
            children: [
              const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                      'تستلزم Firebase Storage وقواعده المنشورة وحسابًا موثقًا واتصالًا بالإنترنت. '
                      'الفيديو والصوت يعملان داخل البطاقة عبر رابط تشغيل مؤقت. '
                      'الرابط الموقّع سرّي ويمكن استخدامه خارج الحساب إذا سُرّب؛ لا تشاركه. '
                      'فقدان الاتصال يوقف تشغيل الملفات السحابية.')),
              HorizonFlow(spacing: 8, runSpacing: 6, children: [
                FilledButton.tonalIcon(
                    onPressed:
                        busy || _remoteLoading ? null : _uploadRemoteMedia,
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: const Text('رفع ملف سحابي')),
                OutlinedButton.icon(
                    onPressed: _remoteLoading ? null : _loadRemoteMedia,
                    icon: const Icon(Icons.refresh),
                    label: const Text('تحديث المكتبة')),
              ]),
              if (_remoteLoading) const LinearProgressIndicator(),
              if (_remoteMedia == null && !_remoteLoading)
                const Padding(
                    padding: EdgeInsets.all(10),
                    child: Text('اضغط تحديث المكتبة لعرض ملفات حسابك.')),
              for (final media in _remoteMedia ?? <StudioRemoteMediaItem>[])
                ListTile(
                    title: Text(media.name),
                    subtitle: Text(
                        '${media.mime} • ${(media.bytes / 1024 / 1024).toStringAsFixed(1)} MB'),
                    leading: const Icon(Icons.cloud_done_outlined),
                    trailing: IconButton(
                        tooltip: 'حذف الوسيط نهائيًا',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: _remoteLoading
                            ? null
                            : () => _deleteRemoteMedia(media))),
            ],
          ),
          StudioRequirementsPanel(
              cards: HomeDynamicCards.normalize(prefs['dynamicCards']).length,
              groups: HomeDynamicCards.groups(prefs['dynamicCards']).length),
          ExpansionTile(
            leading: const Icon(Icons.history_outlined),
            title: const Text('سجل تعديل الاستوديو'),
            subtitle: Text(
                'آخر ${StudioRevisionLog.normalize(prefs['studioRevisions']).length} تغيير محلي • دون محتويات خاصة'),
            children: [
              const Padding(
                  padding: EdgeInsets.all(10),
                  child: Text(
                      'يسجل وقت ونوع التعديل فقط. لا يمثل سجلًا أمنيًا، لكن يمكنك إنشاء نقطة استعادة دائمة مستقلة من المركز الموجود أعلاه.')),
              for (final event
                  in StudioRevisionLog.normalize(prefs['studioRevisions'])
                      .reversed
                      .take(12))
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.edit_note_outlined),
                  title: Text(event['action'] == 'undo_redo'
                      ? 'تراجع أو إعادة'
                      : 'حفظ تعديل'),
                  subtitle: Text('${event['category']} • ${event['at']}'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
                child: Text('منشئ البطاقات الديناميكي',
                    style: Theme.of(context).textTheme.titleLarge)),
            FilledButton.icon(
                onPressed:
                    busy || error != null ? null : () => _editDynamicCard(),
                icon: const Icon(Icons.add),
                label: const Text('بطاقة جديدة')),
          ]),
          const Text(
              'بطاقات محلية قابلة للإضافة والتحرير والنسخ والإخفاء وإعادة الترتيب. حد أمان التخزين: 128 بطاقة.'),
          ExpansionTile(
            key: const PageStorageKey('studio_learning_suites_v572'),
            leading: const Icon(Icons.collections_bookmark_outlined),
            title: const Text('مكتبة مساحات التعلم الجاهزة'),
            subtitle: const Text(
                'ست مجموعات مؤسسية متعددة البطاقات؛ إضافة ذرية دون تغيير البطاقات السابقة.'),
            children: [
              const Padding(
                  padding: EdgeInsets.all(10),
                  child: Text(
                      'كل مساحة تحتوي 3–4 بطاقات مترابطة جاهزة للتحرير. المعاينة قبل الإضافة، ولا يتم حذف أو تعديل البطاقات السابقة.')),
              for (final suite in StudioTemplateCollections.collections.entries)
                ListTile(
                    leading: const Icon(Icons.dashboard_customize_outlined),
                    title: Text(suite.value['title'] as String),
                    subtitle: Text(
                        '${StudioTemplateCollections.count(suite.key)} بطاقات • ${(suite.value['group'] as String)}'),
                    trailing: OutlinedButton(
                        onPressed: busy || error != null
                            ? null
                            : () => _installStudioCollection(suite.key),
                        child: const Text('معاينة وإضافة'))),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            inputFormatters: [
              LengthLimitingTextInputFormatter(TextLimits.short)
            ],
            decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                labelText: 'البحث في البطاقات ومحتوياتها',
                border: OutlineInputBorder()),
            onChanged: (value) => setState(() => dynamicQuery = value),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final option in const {
              'all': 'الكل',
              'visible': 'الظاهرة',
              'hidden': 'المخفية',
              'favorite': 'المفضلة',
              'locked': 'المقفلة'
            }.entries)
              ChoiceChip(
                  label: Text(option.value),
                  selected: dynamicFilter == option.key,
                  onSelected: (_) =>
                      setState(() => dynamicFilter = option.key)),
            OutlinedButton.icon(
                icon: const Icon(Icons.visibility_outlined),
                label: const Text('إظهار الجميع'),
                onPressed: busy || error != null
                    ? null
                    : () => _bulkDynamicVisibility(true)),
            OutlinedButton.icon(
                icon: const Icon(Icons.visibility_off_outlined),
                label: const Text('إخفاء الجميع'),
                onPressed: busy || error != null
                    ? null
                    : () => _bulkDynamicVisibility(false)),
            PopupMenuButton<String>(
                tooltip: 'تخطيط البطاقات لجميع الأجهزة',
                onSelected: _applyDynamicProfile,
                itemBuilder: (_) => const [
                      PopupMenuItem(
                          value: 'compact',
                          child:
                              Text('تخطيط مكثف — 3 أعمدة تابلت / 2 كمبيوتر')),
                      PopupMenuItem(
                          value: 'balanced',
                          child:
                              Text('تخطيط متوازن — 3 أعمدة تابلت / 3 كمبيوتر')),
                      PopupMenuItem(
                          value: 'comfortable',
                          child: Text('تخطيط مريح — عرض كامل')),
                    ],
                child: const Chip(
                    avatar: Icon(Icons.view_quilt_outlined),
                    label: Text('تخطيطات جماعية'))),
          ]),
          Wrap(spacing: 8, runSpacing: 8, children: [
            ChoiceChip(
                label: const Text('جميع المجموعات'),
                selected: dynamicGroup == 'all',
                onSelected: (_) => setState(() => dynamicGroup = 'all')),
            for (final group in HomeDynamicCards.groups(prefs['dynamicCards']))
              ChoiceChip(
                  label: Text(group),
                  selected: dynamicGroup == group,
                  onSelected: (_) => setState(() => dynamicGroup = group)),
            if (dynamicGroup != 'all')
              PopupMenuButton<String>(
                  tooltip: 'إجراءات المجموعة المختارة',
                  enabled: !busy && error == null,
                  onSelected: _groupOperation,
                  itemBuilder: (_) => const [
                        PopupMenuItem(
                            value: 'rename',
                            child: Text('إعادة تسمية المجموعة')),
                        PopupMenuItem(
                            value: 'favorite',
                            child: Text('إضافة بطاقات المجموعة إلى المفضلة')),
                        PopupMenuItem(
                            value: 'unfavorite',
                            child: Text('إزالة المجموعة من المفضلة')),
                        PopupMenuItem(
                            value: 'show',
                            child: Text('إظهار بطاقات المجموعة')),
                        PopupMenuItem(
                            value: 'hide',
                            child: Text('إخفاء بطاقات المجموعة')),
                      ],
                  child: const Chip(
                      avatar: Icon(Icons.tune_outlined),
                      label: Text('إدارة المجموعة'))),
          ]),
          const SizedBox(height: 8),
          ExpansionTile(
            key: const PageStorageKey('dynamic_device_drag_order'),
            leading: const Icon(Icons.drag_indicator),
            title: const Text('الترتيب بالسحب لكل جهاز'),
            subtitle: const Text(
                'ترتيب الهاتف واللوحي والكمبيوتر مستقل؛ البطاقات المقفلة ثابتة.'),
            children: [
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final device in const {
                  'phone': 'هاتف',
                  'tablet': 'لوحي',
                  'desktop': 'حاسوب'
                }.entries)
                  ChoiceChip(
                      label: Text(device.value),
                      selected: dynamicOrderDevice == device.key,
                      onSelected: (_) =>
                          setState(() => dynamicOrderDevice = device.key)),
              ]),
              const SizedBox(height: 6),
              Builder(builder: (context) {
                final allCards = HomeDynamicCards.orderedCards(
                    prefs['dynamicCards'], dynamicOrderDevice);
                if (allCards.isEmpty) {
                  return const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('أضف بطاقة أولًا لتفعيل الترتيب.'));
                }
                return SizedBox(
                    height: (allCards.length * 64.0).clamp(90.0, 450.0),
                    child: ReorderableListView.builder(
                      buildDefaultDragHandles: false,
                      itemCount: allCards.length,
                      itemBuilder: (context, index) {
                        final entry = allCards[index];
                        final locked = entry['locked'] == true;
                        return ListTile(
                          key: ValueKey(
                              'dynamic_drag_${dynamicOrderDevice}_${entry['id']}'),
                          leading: locked
                              ? const Icon(Icons.lock_outline)
                              : ReorderableDragStartListener(
                                  index: index,
                                  enabled: !busy && error == null,
                                  child: const Icon(Icons.drag_indicator)),
                          title: Text(entry['title'].toString(),
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                              '${index + 1} • ${locked ? 'مقفلة' : 'اسحب الأيقونة لنقل البطاقة'}'),
                          trailing: Icon(entry['visible'] == true
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined),
                        );
                      },
                      onReorderItem: (from, to) {
                        _reorderDynamicForDevice(from, to);
                      },
                    ));
              }),
            ],
          ),
          ExpansionTile(
            key: const PageStorageKey('studio_absolute_canvas_editor'),
            leading: const Icon(Icons.dashboard_customize_outlined),
            title: const Text('محرك التموضع الحر للبطاقات — شبكة إحداثيات'),
            subtitle: const Text(
                'تخطيط مستقل للأجهزة • سحب الموضع أو التحكم بالحجم • منع التداخل والقفل'),
            children: [
              Wrap(spacing: 8, children: [
                for (final device in StudioFreeCanvas.devices.keys)
                  ChoiceChip(
                      label: Text(const {
                        'phone': 'هاتف',
                        'tablet': 'لوحي',
                        'desktop': 'حاسوب'
                      }[device]!),
                      selected: dynamicOrderDevice == device,
                      onSelected: (_) =>
                          setState(() => dynamicOrderDevice = device)),
                FilterChip(
                    label: const Text('تفعيل التخطيط الحر لهذا الجهاز'),
                    selected: StudioFreeCanvas.enabled(
                        prefs['studioCanvasLayouts'], dynamicOrderDevice),
                    onSelected: busy || error != null
                        ? null
                        : (value) => _save({
                              ...prefs,
                              'studioCanvasLayouts': StudioFreeCanvas.toggle(
                                  prefs['studioCanvasLayouts'],
                                  dynamicOrderDevice,
                                  value)
                            })),
                TextButton.icon(
                    onPressed: busy || error != null
                        ? null
                        : () async {
                            final answer = await showSettledDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                        title: const Text(
                                            'إعادة ترتيب مساحة العمل؟'),
                                        content: const Text(
                                            'سيعاد توزيع البطاقات تلقائيًا لهذا الجهاز فقط. يمكنك التراجع عن العملية.'),
                                        actions: [
                                          TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(ctx, false),
                                              child: const Text('إلغاء')),
                                          FilledButton(
                                              onPressed: () =>
                                                  Navigator.pop(ctx, true),
                                              child: const Text('إعادة الضبط'))
                                        ]));
                            if (answer == true) {
                              await _save({
                                ...prefs,
                                'studioCanvasLayouts': StudioFreeCanvas.reset(
                                    prefs['studioCanvasLayouts'],
                                    dynamicOrderDevice)
                              });
                            }
                          },
                    icon: const Icon(Icons.restart_alt),
                    label: const Text('إعادة توزيع هذا الجهاز')),
                OutlinedButton.icon(
                    onPressed:
                        busy || error != null ? null : _compactStudioCanvas,
                    icon: const Icon(Icons.auto_fix_high_outlined),
                    label: const Text('إزالة الفراغات مع حفظ المقفلة')),
              ]),
              const Text(
                  'التعديل هنا مستقل عن ترتيب الشبكة القديم. يمنع تداخل البطاقات؛ إذا تعارض الموضع، لا يُحفظ التغيير.'),
              if (HomeDynamicCards.normalize(prefs['dynamicCards']).isNotEmpty)
                SizedBox(
                    height: 450,
                    child: SingleChildScrollView(
                        child: LayoutBuilder(
                            builder: (context, constraints) =>
                                StudioFreeCanvasBoard(
                                  cards: HomeDynamicCards.normalize(
                                      prefs['dynamicCards']),
                                  config: prefs['studioCanvasLayouts'],
                                  device: dynamicOrderDevice,
                                  onMove: busy || error != null
                                      ? null
                                      : (id, dx, dy) =>
                                          _changeCanvas(id, dx: dx, dy: dy),
                                  onResize: busy || error != null
                                      ? null
                                      : (id, dw, dh) =>
                                          _changeCanvas(id, dw: dw, dh: dh),
                                  tileBuilder: (card) => Card(
                                      child: Padding(
                                          padding: const EdgeInsets.all(8),
                                          child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                Text(card['title'].toString(),
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis),
                                                Text(
                                                    '(${card['id']}) • ${card['group']}',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis),
                                              ]))),
                                )))),
            ],
          ),
          const SizedBox(height: 10),
          if (dynamicGroup != 'all')
            PopupMenuButton<String>(
                tooltip: 'قوالب الألوان للمجموعة المحددة',
                enabled: !busy && error == null,
                onSelected: (preset) => _updateDynamicCards(
                    StudioAppearanceEngine.applyGroup(
                        prefs['dynamicCards'], dynamicGroup, preset)),
                itemBuilder: (_) => [
                      for (final name in StudioAppearanceEngine.palettes.keys)
                        PopupMenuItem(
                            value: name,
                            child: Text('تطبيق طابع $name على المجموعة'))
                    ],
                child: const Chip(
                    avatar: Icon(Icons.palette_outlined),
                    label: Text('هوية المجموعة بالألوان'))),
          Text(
              'صور مضمنة: ${HomeDynamicCards.normalize(prefs['dynamicCards']).fold<int>(0, (n, card) => n + HomeDynamicCards.components(card['components']).where((c) => c['type'] == 'image').length)} • الحد الآمن: صورة واحدة لكل بطاقة / 2 ميجابايت لجميع البطاقات',
              style: Theme.of(context).textTheme.bodySmall),
          Text(
              'إجمالي البطاقات: ${HomeDynamicCards.normalize(prefs['dynamicCards']).length} / ${HomeDynamicCards.maxCards}',
              style: Theme.of(context).textTheme.bodySmall),
          for (final entry in HomeDynamicCards.searchCards(
              prefs['dynamicCards'], dynamicQuery,
              visibility: dynamicFilter, group: dynamicGroup))
            Card(
                child: ListTile(
              title: Text(entry['title'].toString()),
              subtitle: Text(
                  '${entry['group'] == '' ? 'بدون مجموعة' : entry['group']} • ${entry['locked'] == true ? 'مقفلة • ' : ''}${entry['favorite'] == true ? 'مفضلة • ' : ''}${entry['kind']} • ${entry['width'] == 'half' ? 'نصف عرض' : 'عرض كامل'} • ${HomeDynamicCards.components(entry['components']).length} مكونات'),
              leading: Icon(entry['visible'] == true
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined),
              onTap: busy ? null : () => _editDynamicCard(entry),
              trailing: PopupMenuButton<String>(
                  onSelected: (action) async {
                    final cards =
                        HomeDynamicCards.normalize(prefs['dynamicCards']);
                    final index =
                        cards.indexWhere((e) => e['id'] == entry['id']);
                    if (index < 0) return;
                    if (action == 'copy_parts') {
                      _copyStudioComponents(entry);
                      return;
                    }
                    if (action == 'paste_parts') {
                      await _pasteStudioComponents(entry['id'] as String);
                      return;
                    }
                    if (action == 'favorite') {
                      cards[index] = {
                        ...entry,
                        'favorite': entry['favorite'] != true
                      };
                      await _updateDynamicCards(cards);
                      return;
                    }
                    if (action == 'lock') {
                      cards[index] = {
                        ...entry,
                        'locked': entry['locked'] != true
                      };
                      await _updateDynamicCards(cards);
                      return;
                    }
                    if (entry['locked'] == true && action != 'edit') {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                          content: Text('افتح قفل البطاقة أولًا.')));
                      return;
                    }
                    if (action == 'edit') {
                      await _editDynamicCard(entry);
                      return;
                    }
                    if (action == 'delete') {
                      final ok = await showSettledDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                                  title: const Text('حذف البطاقة؟'),
                                  content: Text(entry['title'].toString()),
                                  actions: [
                                    TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, false),
                                        child: const Text('إلغاء')),
                                    FilledButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, true),
                                        child: const Text('حذف'))
                                  ]));
                      if (ok != true) return;
                      cards.removeAt(index);
                    } else if (action == 'copy') {
                      if (cards.length >= HomeDynamicCards.maxCards) return;
                      await _updateDynamicCards(HomeDynamicCards.duplicate(
                          cards, entry['id'] as String));
                      return;
                    } else if (action == 'toggle') {
                      cards[index] = {
                        ...entry,
                        'visible': entry['visible'] != true
                      };
                    } else if (action == 'up' && index > 0) {
                      cards.insert(index - 1, cards.removeAt(index));
                    } else if (action == 'down' && index < cards.length - 1) {
                      cards.insert(index + 1, cards.removeAt(index));
                    } else {
                      return;
                    }
                    await _updateDynamicCards(cards);
                  },
                  itemBuilder: (_) => [
                        const PopupMenuItem(
                            value: 'edit', child: Text('تحرير')),
                        const PopupMenuItem(
                            value: 'copy_parts',
                            child: Text('نسخ مكونات البطاقة')),
                        if (_componentClipboard != null)
                          const PopupMenuItem(
                              value: 'paste_parts',
                              child: Text('لصق المكونات المنسوخة')),
                        const PopupMenuItem(
                            value: 'favorite', child: Text('تبديل المفضلة')),
                        const PopupMenuItem(
                            value: 'lock', child: Text('قفل / فتح القفل')),
                        const PopupMenuItem(value: 'copy', child: Text('نسخ')),
                        const PopupMenuItem(
                            value: 'toggle', child: Text('إظهار / إخفاء')),
                        const PopupMenuItem(
                            value: 'up', child: Text('تحريك للأعلى')),
                        const PopupMenuItem(
                            value: 'down', child: Text('تحريك للأسفل')),
                        const PopupMenuItem(
                            value: 'delete', child: Text('حذف')),
                      ]),
            )),
          const SizedBox(height: 18),
          Text('مكتبة البطاقات القابلة للتخصيص',
              style: Theme.of(context).textTheme.titleLarge),
          const Text(
              'أربع خانات قابلة للتكوين: نص، قائمة، مؤشر، واقتباس. يمكن تحريرها ونسخها وتخصيص مظهرها وجدولتها.'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final id in HomeLayout.customIds)
              ActionChip(
                  avatar: const Icon(Icons.add_box_outlined),
                  label: Text((prefs['cardTitles'] as Map?)?[id]?.toString() ??
                      HomeLayout.labels[id]!),
                  onPressed:
                      busy || error != null ? null : () => _editCustomCard(id)),
            for (final id in HomeLayout.customIds)
              if (HomeLayout.normalize(prefs['layoutCards']).contains(id))
                ActionChip(
                    avatar: const Icon(Icons.copy_outlined),
                    label: Text(
                        'نسخ ${((prefs['cardTitles'] as Map?)?[id] ?? HomeLayout.labels[id]).toString()}'),
                    onPressed: busy || error != null
                        ? null
                        : () => _duplicateCustomCard(id)),
          ]),
          const SizedBox(height: 18),
          Text('التصاميم السريعة',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final preset in HomeLayout.presets.entries)
              ActionChip(
                  label: Text(preset.key),
                  avatar:
                      const Icon(Icons.dashboard_customize_outlined, size: 18),
                  onPressed: busy || error != null
                      ? null
                      : () => _save({
                            ...prefs,
                            'layoutCards': [...preset.value]
                          })),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
                child: Text('تصميماتي المحفوظة',
                    style: Theme.of(context).textTheme.titleLarge)),
            FilledButton.tonalIcon(
                onPressed: busy || error != null ? null : _saveNamedLayout,
                icon: const Icon(Icons.save_outlined),
                label: const Text('حفظ تصميم'))
          ]),
          if ((prefs['savedLayouts'] as Map).isEmpty)
            const Text('لم تحفظ تصميماً باسمك بعد.'),
          for (final name in (prefs['savedLayouts'] as Map).keys.cast<String>())
            HorizonListRow(
                title: Text(name),
                leading: const Icon(Icons.dashboard_outlined),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  TextButton(
                      onPressed: busy ? null : () => _applyNamedLayout(name),
                      child: const Text('تطبيق')),
                  IconButton(
                      tooltip: 'حذف التصميم',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: busy ? null : () => _deleteNamedLayout(name)),
                ])),
          const SizedBox(height: 14),
          const Divider(height: 30),
          Text('تخطيطات متجاوبة مستقلة',
              style: Theme.of(context).textTheme.titleLarge),
          const Text('خصص ترتيب البطاقات وظهورها والكثافة لكل حجم شاشة. '
              'لا يتغير التخطيط الأساسي إذا لم تحفظ تخصيصاً لهذا المقاس.'),
          for (final viewport in HomeLayout.viewportIds)
            HorizonListRow(
                leading: Icon(switch (viewport) {
                  'phone' => Icons.smartphone_outlined,
                  'tablet' => Icons.tablet_outlined,
                  _ => Icons.desktop_windows_outlined,
                }),
                title: Text(const {
                  'phone': 'الهاتف (< 600)',
                  'tablet': 'اللوحي (600–999)',
                  'desktop': 'الحاسوب (1000+)'
                }[viewport]!),
                subtitle: Text(
                    (prefs['layoutProfiles'] as Map).containsKey(viewport)
                        ? 'تخطيط خاص محفوظ'
                        : 'يرث إعدادات التصميم العام'),
                trailing: Wrap(children: [
                  IconButton(
                      tooltip: 'تخصيص التخطيط',
                      icon: const Icon(Icons.tune),
                      onPressed: busy || error != null
                          ? null
                          : () => _configureViewport(viewport)),
                  if ((prefs['layoutProfiles'] as Map).containsKey(viewport))
                    IconButton(
                        tooltip: 'إلغاء التخطيط الخاص',
                        icon: const Icon(Icons.restore),
                        onPressed: busy || error != null
                            ? null
                            : () => _clearViewport(viewport)),
                ])),
          const Divider(height: 24),
          Text('النسخ الاحتياطي للتصميم',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          HorizonFlow(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
                onPressed: busy || error != null ? null : _exportDesign,
                icon: const Icon(Icons.copy_all_outlined),
                label: const Text('نسخ التصميم إلى الحافظة')),
            OutlinedButton.icon(
                onPressed: busy || error != null ? null : _importDesign,
                icon: const Icon(Icons.restore_page_outlined),
                label: const Text('استيراد تصميم محفوظ')),
          ]),
          const SizedBox(height: 12),
          Text('إدارة البطاقات — اسحب أو استخدم أزرار النقل',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(
              'ظاهرة: ${visible.length} • مخفية: ${hidden.length} • يمكنك التراجع عن أي تعديل',
              style: Theme.of(context).textTheme.bodySmall),
          HorizonFlow(spacing: 8, runSpacing: 6, children: [
            OutlinedButton.icon(
                onPressed: busy || error != null || hidden.isEmpty
                    ? null
                    : _showAllCards,
                icon: const Icon(Icons.visibility_outlined),
                label: const Text('إظهار الكل')),
            OutlinedButton.icon(
                onPressed: busy || error != null || visible.isEmpty
                    ? null
                    : _hideAllCards,
                icon: const Icon(Icons.visibility_off_outlined),
                label: const Text('إخفاء الكل')),
          ]),
          const SizedBox(height: 8),
          if (visible.isEmpty)
            HorizonEmptyState(
                icon: Icons.inbox_outlined,
                title: 'كل البطاقات مخفية. أظهر بطاقة من القائمة أدناه.'),
          SizedBox(
              height: visible.length * 76.0 + 8,
              child: HorizonReorderableListView.builder(
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: visible.length,
                itemBuilder: (ctx, index) {
                  final id = visible[index];
                  final color =
                      (prefs['cardColors'] as Map<String, dynamic>)[id]
                          ?.toString();
                  final tint = color != null
                      ? int.tryParse('FF$color', radix: 16)
                      : null;
                  return HorizonPanel(
                      padding: EdgeInsets.zero,
                      key: ValueKey(id),
                      child: HorizonListRow(
                          leading: ReorderableDragStartListener(
                              index: index,
                              child: const Icon(Icons.drag_indicator)),
                          title: Text(HomeLayout.labels[id] ?? id),
                          subtitle: Text('اسحب الأيقونة للترتيب • '
                              '${(prefs['cardWidth'] as Map)[id] == 'half' || ((prefs['cardWidth'] as Map)[id] == null && !const {
                                    'welcome',
                                    'smart_day',
                                    'quick_actions'
                                  }.contains(id)) ? 'عمود في الشبكة' : 'عرض كامل'}'),
                          trailing: PopupMenuButton<String>(
                              constraints: const BoxConstraints(
                                  minWidth: 210, maxWidth: 350, maxHeight: 430),
                              position: PopupMenuPosition.under,
                              tooltip: 'تعديل البطاقة',
                              enabled: !busy && error == null,
                              icon: Icon(Icons.more_vert,
                                  color: tint == null ? null : Color(tint)),
                              onSelected: (action) {
                                if (action == 'up') _moveCard(id, -1);
                                if (action == 'down') _moveCard(id, 1);
                                if (action == 'design') _editCard(id);
                                if (action == 'content') _editCustomCard(id);
                                if (action == 'reset') _resetCard(id);
                                if (action == 'color') _color(id);
                                if (action == 'size') _size(id);
                                if (action == 'visibility') _visibility(id);
                                if (action == 'context') _contextRule(id);
                                if (action == 'hide') {
                                  _save({
                                    ...prefs,
                                    'layoutCards': HomeLayout.setVisible(
                                        visible, id, false)
                                  });
                                }
                              },
                              itemBuilder: (_) => [
                                    if (HomeLayout.customIds.contains(id))
                                      AcademyPremiumMenu.action<String>(
                                          'content',
                                          'تحرير محتوى البطاقة',
                                          Icons.edit_note_outlined),
                                    if (index > 0)
                                      AcademyPremiumMenu.action<String>(
                                          'up',
                                          'نقل البطاقة للأعلى',
                                          Icons.arrow_upward_rounded),
                                    if (index < visible.length - 1)
                                      AcademyPremiumMenu.action<String>(
                                          'down',
                                          'نقل البطاقة للأسفل',
                                          Icons.arrow_downward_rounded),
                                    AcademyPremiumMenu.action<String>(
                                        'design',
                                        'العنوان والأيقونة وطابع البطاقة',
                                        Icons.dashboard_customize_outlined),
                                    AcademyPremiumMenu.action<String>(
                                        'reset',
                                        'استعادة تصميم البطاقة الافتراضي',
                                        Icons.restart_alt_rounded),
                                    AcademyPremiumMenu.action<String>(
                                        'color',
                                        'استوديو الألوان والتدرجات والظلال',
                                        Icons.palette_outlined),
                                    AcademyPremiumMenu.action<String>(
                                        'size',
                                        'العرض والحجم',
                                        Icons.aspect_ratio_outlined),
                                    AcademyPremiumMenu.action<String>(
                                        'visibility',
                                        'جدولة ظهور البطاقة',
                                        Icons.schedule_outlined),
                                    AcademyPremiumMenu.action<String>(
                                        'context',
                                        'ظهور حسب سياق التعلم',
                                        Icons.rule_outlined),
                                    AcademyPremiumMenu.action<String>(
                                        'hide',
                                        'إخفاء البطاقة',
                                        Icons.visibility_off_outlined),
                                  ])));
                },
                onReorder: (a, b) {
                  if (b > a) b--;
                  // Normalize the insertion index before using the adjusted reorder helper.
                  if (a == b ||
                      a < 0 ||
                      a >= visible.length ||
                      b < 0 ||
                      b >= visible.length) {
                    return;
                  }
                  _save({
                    ...prefs,
                    'layoutCards': HomeLayout.reorderAdjusted(visible, a, b)
                  });
                },
              )),
          if (hidden.isNotEmpty) ...[
            Text('البطاقات المخفية',
                style: Theme.of(context).textTheme.titleLarge),
            for (final id in hidden)
              HorizonListRow(
                  leading: const Icon(Icons.visibility_outlined),
                  title: Text(HomeLayout.labels[id] ?? id),
                  trailing: TextButton(
                      onPressed: busy
                          ? null
                          : () => _save({
                                ...prefs,
                                'layoutCards':
                                    HomeLayout.setVisible(visible, id, true)
                              }),
                      child: const Text('إظهار'))),
          ],
          const SizedBox(height: 14),
          Text('استوديو المعاينة المباشرة',
              style: Theme.of(context).textTheme.titleLarge),
          const Text(
              'عاين البطاقات على الهاتف واللوحي والحاسوب. اسحب مقبض الزاوية عموديًا لضبط الارتفاع، وأفقيًا لليمين للعرض الكامل أو لليسار لنصف العرض. المعاينة لا تغيّر بيانات الدراسة.'),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final device in HomeLayout.viewportIds)
              ChoiceChip(
                  avatar: Icon(
                      switch (device) {
                        'phone' => Icons.smartphone_outlined,
                        'tablet' => Icons.tablet_outlined,
                        _ => Icons.desktop_windows_outlined,
                      },
                      size: 18),
                  label: Text(const {
                    'phone': 'هاتف',
                    'tablet': 'لوحي',
                    'desktop': 'حاسوب'
                  }[device]!),
                  selected: previewDevice == device,
                  onSelected: (_) => setState(() => previewDevice = device)),
            FilterChip(
                label: const Text('عرض كل البطاقات'),
                selected: previewAll,
                onSelected: (value) => setState(() => previewAll = value)),
          ]),
          const SizedBox(height: 12),
          LayoutBuilder(builder: (context, constraints) {
            final simulatedWidth = switch (previewDevice) {
              'phone' => 360.0,
              'tablet' => 760.0,
              _ => 1120.0,
            };
            final selected = HomeLayout.forWidth(prefs, simulatedWidth);
            final cards = HomeLayout.normalize(selected['layoutCards']);
            final columns = previewDevice == 'phone'
                ? 1
                : ((selected['layoutColumns'] as int? ?? 0) == 0
                    ? (previewDevice == 'tablet' ? 2 : 3)
                    : (selected['layoutColumns'] as int).clamp(1, 4));
            final gap = (selected['layoutGap'] as num?)?.toDouble() ?? 12.0;
            final maxWidth = constraints.maxWidth < simulatedWidth
                ? constraints.maxWidth
                : simulatedWidth;
            final cardWidth = (maxWidth - (columns - 1) * gap) / columns;
            final shown = previewAll ? cards : cards.take(6).toList();
            return Center(
                child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: simulatedWidth),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                    border: Border.all(
                        color: Theme.of(context).colorScheme.outlineVariant),
                    borderRadius: AcademyDesignMetrics.scaled(context, 20)),
                child: Wrap(spacing: gap, runSpacing: gap, children: [
                  for (final id in shown)
                    SizedBox(
                        width: columns == 1 ||
                                (prefs['cardWidth'] as Map)[id] == 'full' ||
                                ((prefs['cardWidth'] as Map)[id] == null &&
                                    const {
                                      'welcome',
                                      'smart_day',
                                      'quick_actions'
                                    }.contains(id))
                            ? maxWidth - 24
                            : cardWidth - 24 / columns,
                        child: _previewCard(id)),
                ]),
              ),
            ));
          }),
          const SizedBox(height: 8),
          const Text(
              'هذه معاينة تخطيطية وليست عرضًا حيًا لبيانات البطاقات. لتعديل بطاقة اضغط عليها في المعاينة.'),
          const SizedBox(height: 14),
          Text('كثافة العرض', style: Theme.of(context).textTheme.titleLarge),
          Wrap(spacing: 7, runSpacing: 7, children: [
            for (final mode in HomeLayout.densityModes)
              ChoiceChip(
                  label: Text(HomeLayout.densityName(mode)),
                  selected: prefs['layoutDensity'] == mode,
                  onSelected: busy
                      ? null
                      : (_) => _save({...prefs, 'layoutDensity': mode})),
          ]),
          const SizedBox(height: 12),
          Text(
              'أعمدة البطاقات في الشاشات الواسعة: ${prefs['layoutColumns'] == 0 ? 'تلقائي' : prefs['layoutColumns']}'),
          Slider(
              value: columnsDraft,
              min: 0,
              max: 4,
              divisions: 4,
              label:
                  '${prefs['layoutColumns'] == 0 ? 'تلقائي' : prefs['layoutColumns']}',
              onChanged:
                  busy ? null : (value) => setState(() => columnsDraft = value),
              onChangeEnd: busy
                  ? null
                  : (value) =>
                      _save({...prefs, 'layoutColumns': value.round()})),
          Text('المسافة بين البطاقات: ${(prefs['layoutGap'] as num).round()}'),
          Slider(
              value: gapDraft,
              min: 4,
              max: 30,
              divisions: 13,
              onChanged: busy ? null : (v) => setState(() => gapDraft = v),
              onChangeEnd:
                  busy ? null : (v) => _save({...prefs, 'layoutGap': v})),
          const SizedBox(height: 12),
          const Text(
              'كل بطاقة قابلة للترتيب والإخفاء وتخصيص اللون والحجم والعرض. '
              'في الشاشات الضيقة يُستخدم العرض الكامل لضمان وضوح المحتوى.'),
        ]));
  }
}
