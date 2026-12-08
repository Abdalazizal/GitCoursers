import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/security/academy_firebase.dart';
import 'foundation_design.dart';
import 'foundation_recognition_board_emergency_panel.dart';

class FoundationRecognitionCatalogScreen extends StatelessWidget {
  const FoundationRecognitionCatalogScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'مصمم الرتب والشارات',
      builder: (_) => _FoundationRecognitionCatalogScreenBody());
}

class _FoundationRecognitionCatalogScreenBody extends StatefulWidget {
  const _FoundationRecognitionCatalogScreenBody();

  @override
  State<_FoundationRecognitionCatalogScreenBody> createState() =>
      _CatalogState();
}

class _CatalogState extends State<_FoundationRecognitionCatalogScreenBody> {
  final _institution = TextEditingController();
  final _uid = FirebaseAuth.instance.currentUser?.uid;
  StreamSubscription<User?>? _auth;
  bool _busy = false, _invalid = false, _enabled = false;
  String? _loadedInstitution, _message;
  int _revision = 0, _generation = 0;
  final _history = <Map<String, dynamic>>[];
  int? _historyCursor;
  final _backups = <Map<String, dynamic>>[];
  String? _backupCursor;
  bool _backupsLoaded = false;
  static const _icons = {
    'trophy': 'كأس',
    'star': 'نجمة',
    'medal': 'وسام',
    'book': 'كتاب',
    'target': 'هدف',
    'shield': 'درع'
  };
  static const _colors = {
    'blue': 'أزرق',
    'gold': 'ذهبي',
    'green': 'أخضر',
    'purple': 'بنفسجي',
    'teal': 'فيروزي'
  };
  void _clearBackups() {
    _backups.clear();
    _backupCursor = null;
    _backupsLoaded = false;
  }

  bool _historyLoaded = false;
  void _clearHistory() {
    _history.clear();
    _historyCursor = null;
    _historyLoaded = false;
  }

  final _levels = <Map<String, dynamic>>[], _badges = <Map<String, dynamic>>[];
  static const _metrics = {
    'points': 'النقاط',
    'assignmentCount': 'عدد الواجبات',
    'quizCount': 'عدد الاختبارات'
  };
  bool get _same =>
      !_invalid &&
      _uid != null &&
      FirebaseAuth.instance.currentUser?.uid == _uid;
  @override
  void initState() {
    super.initState();
    _auth = FirebaseAuth.instance.authStateChanges().listen((u) {
      if (mounted && u?.uid != _uid) {
        setState(() {
          _invalid = true;
          _institution.clear();
          _loadedInstitution = null;
          _levels.clear();
          _badges.clear();
          _clearHistory();
          _clearBackups();
        });
      }
    });
  }

  @override
  void dispose() {
    _auth?.cancel();
    _institution.dispose();
    super.dispose();
  }

  Future<void> _run(bool save) async {
    if (_busy || !_same) return;
    final institution = _institution.text.trim();
    if (institution.isEmpty || (save && institution != _loadedInstitution)) {
      return;
    }
    if (save) {
      final valid = _levels.isNotEmpty &&
          _levels.first['minimum'] == 0 &&
          _levels.asMap().entries.every((e) =>
              e.value['name'].toString().trim().length >= 2 &&
              e.value['minimum'] is int &&
              (e.key == 0 ||
                  (e.value['minimum'] as int) >
                      (_levels[e.key - 1]['minimum'] as int))) &&
          _badges.every((e) =>
              e['name'].toString().trim().length >= 2 &&
              e['minimum'] is int &&
              (e['minimum'] as int) > 0);
      if (!valid) {
        setState(() => _message =
            'تحقق من الأسماء والحدود: أول رتبة تبدأ بصفر، والحدود تصاعدية، والشارات تبدأ من 1.');
        return;
      }
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await ensureAcademyAppCheck();
      if (!_same) return;
      final r = await FirebaseFunctions.instanceFor(region: 'us-central1')
          .sessionCallable(save
              ? 'foundationSaveRecognitionCatalog'
              : 'foundationGetRecognitionCatalog')
          .call({
        'institutionId': institution,
        if (save)
          'catalog': {
            'revision': _revision,
            'boardEnabled': _enabled,
            'levels': _levels,
            'badges': _badges
          }
      });
      if (!mounted || !_same) return;
      final p = Map<String, dynamic>.from((r.data as Map)['catalog'] as Map);
      setState(() {
        _loadedInstitution = institution;
        _revision = p['revision'] as int;
        _enabled = p['boardEnabled'] as bool;
        _levels
          ..clear()
          ..addAll((p['levels'] as List)
              .map((e) => Map<String, dynamic>.from(e as Map)));
        _badges
          ..clear()
          ..addAll((p['badges'] as List)
              .map((e) => Map<String, dynamic>.from(e as Map)));
        _generation++;
        _clearHistory();
        _clearBackups();
        _message =
            save ? 'تم حفظ السياسة وتدقيقها.' : 'تم تحميل سياسة المؤسسة.';
      });
    } catch (_) {
      if (mounted && _same) {
        setState(() => _message =
            'تعذر التنفيذ. تحقق من الصلاحيات والقيم الفريدة وأعد تحميل السياسة إذا تغيرت مراجعتها.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadHistory(bool reset) async {
    if (_busy || !_same || _loadedInstitution == null) return;
    final institution = _loadedInstitution!;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await ensureAcademyAppCheck();
      if (!_same) return;
      final r = await FirebaseFunctions.instanceFor(region: 'us-central1')
          .sessionCallable('foundationRecognitionCatalogHistory')
          .call({
        'institutionId': institution,
        'beforeRevision': reset ? null : _historyCursor
      });
      if (!mounted || !_same || institution != _loadedInstitution) return;
      final data = Map<String, dynamic>.from(r.data as Map);
      setState(() {
        if (reset) _history.clear();
        _history.addAll((data['entries'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map)));
        _historyCursor = data['nextBeforeRevision'] as int?;
        _historyLoaded = true;
      });
    } catch (_) {
      if (mounted && _same) {
        setState(() => _message = 'تعذر تحميل تاريخ السياسة.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _previewHistorical(Map row) async {
    final catalog = row['catalog'] as Map;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text('معاينة مراجعة ${catalog['revision']}'),
                content: SingleChildScrollView(
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(
                          'لوحة الشرف: ${catalog['boardEnabled'] == true ? 'مفعلة' : 'متوقفة'}'),
                      for (final level in catalog['levels'] as List)
                        Text('${level['name']} — ${level['minimum']} نقطة'),
                      for (final badge in catalog['badges'] as List)
                        Text(
                            '${badge['name']} — ${_metrics[badge['metric']]}: ${badge['minimum']}'),
                      const Text(
                          'تحميل هذه القيم إلى محرر السياسة لا يغير الخادم. للحفظ، راجع القيم واضغط زر الحفظ، وستنشأ مراجعة جديدة.'),
                    ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تحميل القيم للمحرر'))
                ]));
    if (ok != true || !mounted || !_same) return;
    setState(() {
      _enabled = catalog['boardEnabled'] == true;
      _levels
        ..clear()
        ..addAll((catalog['levels'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map)));
      _badges
        ..clear()
        ..addAll((catalog['badges'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map)));
      _generation++;
      _message = 'تم تحميل القيم التاريخية للمحرر، ولم تُحفظ بعد.';
    });
  }

  Future<Map<String, dynamic>> _backupCall(
      String name, Map<String, dynamic> extra) async {
    await ensureAcademyAppCheck();
    if (!_same) throw StateError('account');
    final r = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable(name)
        .call({'institutionId': _loadedInstitution!, ...extra});
    if (!_same) throw StateError('account');
    return Map<String, dynamic>.from(r.data as Map);
  }

  Future<void> _backupAction(String action, {String? id}) async {
    if (_busy || !_same || _loadedInstitution == null) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (action == 'create') {
        final r = await _backupCall('foundationCreateRecognitionBackup', {});
        if (mounted && _same) {
          setState(() => _message = r['existing'] == true
              ? 'نسخة هذه المراجعة موجودة.'
              : 'تم حفظ نسخة مستقلة من سياسة المؤسسة المحفوظة.');
        }
      } else if (action == 'preview') {
        final r = await _backupCall(
            'foundationPreviewRecognitionBackup', {'backupId': id});
        if (!mounted || !_same) return;
        final catalog = (r['backup'] as Map)['catalog'] as Map,
            current = r['current'] as Map;
        final ok = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text('معاينة النسخة الاحتياطية'),
                    content: SingleChildScrollView(
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(
                              'المراجعة الحالية: ${current['revision']} • النسخة: ${catalog['revision']}'),
                          Text(
                              'لوحة الشرف: ${current['boardEnabled']} ← ${catalog['boardEnabled']}'),
                          const Text('القيم المحفوظة في النسخة:'),
                          for (final rank in catalog['levels'] as List)
                            Text('${rank['name']} — ${rank['minimum']}'),
                          for (final badge in catalog['badges'] as List)
                            Text(
                                '${badge['name']} — ${_metrics[badge['metric']]}: ${badge['minimum']} • ${badge['additional'] ?? ''} • ${badge['style'] ?? ''}'),
                          const Text(
                              'الاستعادة ستنشئ مراجعة جديدة وتستبدل قيم المحرر غير المحفوظة.'),
                        ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('استعادة هذه النسخة'))
                    ]));
        if (ok != true || !mounted || !_same) return;
        final saved = await _backupCall('foundationRestoreRecognitionBackup',
            {'backupId': id, 'expectedRevision': current['revision']});
        if (!mounted || !_same) return;
        final p = saved['catalog'] as Map;
        setState(() {
          _revision = p['revision'] as int;
          _enabled = p['boardEnabled'] == true;
          _levels
            ..clear()
            ..addAll((p['levels'] as List)
                .map((e) => Map<String, dynamic>.from(e as Map)));
          _badges
            ..clear()
            ..addAll((p['badges'] as List)
                .map((e) => Map<String, dynamic>.from(e as Map)));
          _generation++;
          _clearHistory();
          _message = 'تمت الاستعادة كمراجعة جديدة.';
        });
      } else if (action == 'cleanup') {
        final r = await _backupCall('foundationCleanupRecognitionBoard', {});
        if (mounted && _same) {
          setState(() => _message =
              'تم حذف ${r['deleted']} لقطة منتهية؛ تعذر ${r['failed']}. ${r['mayHaveMore'] == true ? 'يمكن تكرار الفحص.' : ''}');
        }
      } else {
        final r = await _backupCall('foundationListRecognitionBackups',
            {'cursor': action == 'more' ? _backupCursor : null});
        if (mounted && _same) {
          setState(() {
            if (action != 'more') _backups.clear();
            _backups.addAll((r['items'] as List)
                .map((e) => Map<String, dynamic>.from(e as Map)));
            _backupCursor = r['nextCursor'] as String?;
            _backupsLoaded = true;
          });
        }
      }
    } catch (_) {
      if (mounted && _same) {
        setState(() => _message =
            'تعذر التنفيذ؛ تحقق من الصلاحيات وسلامة النسخة، أو حدّث المراجعة الحالية.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _badgeOptions(Map<String, dynamic> row) {
    final style = Map<String, dynamic>.from(
        row['style'] as Map? ?? {'icon': 'trophy', 'color': 'blue'});
    final additional = (row['additional'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    void saveConditions() {
      if (additional.isEmpty) {
        row.remove('additional');
        row.remove('conditionMode');
      } else {
        row['additional'] = additional;
        row['conditionMode'] ??= 'all';
      }
    }

    return Column(children: [
      AcademyDropdownFormField<String>(
          isExpanded: true,
          initialValue: style['icon'] as String,
          decoration: const InputDecoration(labelText: 'رمز الشارة'),
          items: [
            for (final e in _icons.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value))
          ],
          onChanged: _busy
              ? null
              : (v) {
                  if (v != null) {
                    setState(() {
                      style['icon'] = v;
                      row['style'] = style;
                    });
                  }
                }),
      AcademyDropdownFormField<String>(
          isExpanded: true,
          initialValue: style['color'] as String,
          decoration: const InputDecoration(labelText: 'لون الشارة'),
          items: [
            for (final e in _colors.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value))
          ],
          onChanged: _busy
              ? null
              : (v) {
                  if (v != null) {
                    setState(() {
                      style['color'] = v;
                      row['style'] = style;
                    });
                  }
                }),
      if (additional.isNotEmpty)
        AcademyDropdownFormField<String>(
            isExpanded: true,
            initialValue: row['conditionMode'] as String? ?? 'all',
            decoration: const InputDecoration(labelText: 'دمج شروط المنح'),
            items: const [
              DropdownMenuItem(value: 'all', child: Text('كل الشروط')),
              DropdownMenuItem(value: 'any', child: Text('أي شرط'))
            ],
            onChanged: _busy
                ? null
                : (v) {
                    if (v != null) setState(() => row['conditionMode'] = v);
                  }),
      for (var i = 0; i < additional.length; i++)
        Row(key: ValueKey('${row['name']}-$i-$_generation'), children: [
          Expanded(
              child: AcademyDropdownFormField<String>(
                  isExpanded: true,
                  initialValue: additional[i]['metric'] as String,
                  items: [
                    for (final e in _metrics.entries)
                      DropdownMenuItem(value: e.key, child: Text(e.value))
                  ],
                  onChanged: _busy
                      ? null
                      : (v) {
                          if (v != null) {
                            setState(() {
                              additional[i]['metric'] = v;
                              saveConditions();
                            });
                          }
                        })),
          Expanded(
              child: TextFormField(
                  inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.short)
              ],
                  initialValue: '${additional[i]['minimum'] ?? ''}',
                  enabled: !_busy,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'الحد'),
                  onChanged: (v) {
                    additional[i]['minimum'] = int.tryParse(v);
                    saveConditions();
                  })),
          IconButton(
              tooltip: 'إزالة الشرط',
              onPressed: _busy
                  ? null
                  : () => setState(() {
                        additional.removeAt(i);
                        saveConditions();
                        _generation++;
                      }),
              icon: const Icon(Icons.remove_circle_outline))
        ]),
      OutlinedButton(
          onPressed: _busy ||
                  additional.length >= 2 ||
                  _metrics.keys.every((k) =>
                      k == row['metric'] ||
                      additional.any((c) => c['metric'] == k))
              ? null
              : () => setState(() {
                    additional.add({
                      'metric': _metrics.keys.firstWhere((k) =>
                          k != row['metric'] &&
                          !additional.any((c) => c['metric'] == k)),
                      'minimum': 1
                    });
                    saveConditions();
                  }),
          child: const Text('إضافة شرط آخر')),
      const Text('استخدم مؤشرًا مختلفًا لكل شرط.'),
    ]);
  }

  Widget _editor(Map<String, dynamic> row, int i, bool badge) {
    final list = badge ? _badges : _levels;
    return Card(
        key: ValueKey('${badge ? 'b' : 'l'}-$_generation-$i'),
        child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: [
              Row(children: [
                Expanded(
                    child: Text('${badge ? 'شارة' : 'رتبة'} ${i + 1}',
                        style: Theme.of(context).textTheme.titleMedium)),
                IconButton(
                    onPressed: _busy || (!badge && i == 0)
                        ? null
                        : () => setState(() {
                              list.removeAt(i);
                              _generation++;
                            }),
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'حذف')
              ]),
              TextFormField(
                  initialValue: row['name'] as String,
                  enabled: !_busy,
                  maxLength: 50,
                  decoration: const InputDecoration(labelText: 'الاسم'),
                  onChanged: (v) => row['name'] = v),
              if (badge)
                AcademyDropdownFormField<String>(
                    isExpanded: true,
                    initialValue: row['metric'] as String,
                    decoration: const InputDecoration(labelText: 'شرط المنح'),
                    items: [
                      for (final e in _metrics.entries)
                        DropdownMenuItem(value: e.key, child: Text(e.value))
                    ],
                    onChanged: _busy
                        ? null
                        : (v) {
                            if (v != null) setState(() => row['metric'] = v);
                          }),
              TextFormField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  initialValue: '${row['minimum'] ?? ''}',
                  enabled: !_busy && (badge || i > 0),
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'الحد الأدنى'),
                  onChanged: (v) => row['minimum'] = int.tryParse(v)),
              if (badge) _badgeOptions(row),
              if (badge)
                SwitchListTile(
                    title: const Text('تفعيل الشارة'),
                    value: row['enabled'] == true,
                    onChanged: _busy
                        ? null
                        : (v) => setState(() => row['enabled'] = v)),
            ])));
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(title: const Text('مصمم الرتب والشارات')),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            const Text(
                'سياسة مستقلة لكل مؤسسة. الرتب والشارات تحفيزية محسوبة من المحفظة وليست شهادات أو نتائج رسمية.'),
            if (!_same)
              const Text('تغير الحساب؛ أعد فتح الشاشة.')
            else ...[
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  controller: _institution,
                  enabled: !_busy,
                  decoration: const InputDecoration(labelText: 'معرف المؤسسة'),
                  onChanged: (_) => setState(() {
                        _loadedInstitution = null;
                        _clearHistory();
                        _clearBackups();
                      })),
              OutlinedButton.icon(
                  onPressed: _busy ? null : () => _run(false),
                  icon: const Icon(Icons.refresh),
                  label: const Text('تحميل سياسة المؤسسة')),
              if (_busy) const LinearProgressIndicator(),
              if (_message != null) Text(_message!),
              if (_loadedInstitution != null) ...[
                Text('مراجعة $_revision'),
                SwitchListTile(
                    title: const Text('إتاحة لوحة الشرف الاختيارية'),
                    subtitle: const Text('لا يُنشر أي رصيد دون موافقة الطالب.'),
                    value: _enabled,
                    onChanged:
                        _busy ? null : (v) => setState(() => _enabled = v)),
                FoundationRecognitionBoardEmergencyPanel(
                    key: ValueKey(_loadedInstitution),
                    institutionId: _loadedInstitution!),
                Text('الرتب التحفيزية',
                    style: Theme.of(context).textTheme.titleLarge),
                for (var i = 0; i < _levels.length; i++)
                  _editor(_levels[i], i, false),
                OutlinedButton(
                    onPressed: _busy || _levels.length >= 12
                        ? null
                        : () => setState(() => _levels.add({
                              'name': 'رتبة ${_levels.length + 1}',
                              'minimum':
                                  (_levels.last['minimum'] as int? ?? 0) + 100
                            })),
                    child: const Text('إضافة رتبة')),
                Text('الشارات', style: Theme.of(context).textTheme.titleLarge),
                for (var i = 0; i < _badges.length; i++)
                  _editor(_badges[i], i, true),
                OutlinedButton(
                    onPressed: _busy || _badges.length >= 20
                        ? null
                        : () => setState(() => _badges.add({
                              'name': 'شارة ${_badges.length + 1}',
                              'metric': 'points',
                              'minimum': 100,
                              'enabled': true
                            })),
                    child: const Text('إضافة شارة')),
                FilledButton.icon(
                    onPressed: _busy ? null : () => _run(true),
                    icon: const Icon(Icons.save_outlined),
                    label: const Text('حفظ سياسة المؤسسة')),
                OutlinedButton.icon(
                    onPressed: _busy ? null : () => _loadHistory(true),
                    icon: const Icon(Icons.history),
                    label: const Text('تاريخ سياسات المؤسسة')),
                if (_historyLoaded && _history.isEmpty)
                  const HorizonInlineEmpty('لا توجد مراجعات محفوظة.'),
                for (final entry in _history)
                  Card(
                      child: ListTile(
                          title: Text(
                              'مراجعة ${(entry['catalog'] as Map)['revision']}'),
                          subtitle: Text(
                              '${DateTime.fromMillisecondsSinceEpoch(entry['atMs'] as int).toLocal()}'),
                          trailing: const Icon(Icons.history),
                          onTap:
                              _busy ? null : () => _previewHistorical(entry))),
                if (_historyCursor != null)
                  OutlinedButton(
                      onPressed: _busy ? null : () => _loadHistory(false),
                      child: const Text('المزيد من المراجعات')),
                const Divider(),
                Text('النسخ الاحتياطية والخصوصية',
                    style: Theme.of(context).textTheme.titleLarge),
                OutlinedButton(
                    onPressed: _busy ? null : () => _backupAction('create'),
                    child: const Text('نسخ سياسة المؤسسة المحفوظة')),
                OutlinedButton(
                    onPressed: _busy ? null : () => _backupAction('list'),
                    child: const Text('عرض النسخ الاحتياطية')),
                if (_backupsLoaded && _backups.isEmpty)
                  const HorizonInlineEmpty('لا توجد نسخ محفوظة.'),
                for (final b in _backups)
                  Card(
                      child: ListTile(
                          title: Text('نسخة مراجعة ${b['revision']}'),
                          subtitle: Text(
                              '${DateTime.fromMillisecondsSinceEpoch(b['createdAtMs'] as int).toLocal()}'),
                          onTap: _busy
                              ? null
                              : () => _backupAction('preview',
                                  id: b['backupId'] as String))),
                if (_backupCursor != null)
                  OutlinedButton(
                      onPressed: _busy ? null : () => _backupAction('more'),
                      child: const Text('المزيد من النسخ')),
                OutlinedButton(
                    onPressed: _busy ? null : () => _backupAction('cleanup'),
                    child: const Text(
                        'تنظيف لقطات لوحة الشرف المنتهية (حتى 200)')),
              ],
            ],
          ])));
}
