import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/material.dart';

import '../../core/errors/academy_error_text.dart';

typedef ExamSlotLoader = Future<Map<String, dynamic>> Function(
    String cohortId, String from, String to);

class ExamSchedulePicker extends StatefulWidget {
  const ExamSchedulePicker(
      {super.key,
      required this.cohortId,
      required this.initialDay,
      required this.roomTitles,
      required this.load});
  final String cohortId;
  final DateTime initialDay;
  final Map<String, String> roomTitles;
  final ExamSlotLoader load;
  @override
  State<ExamSchedulePicker> createState() => _ExamSchedulePickerState();
}

class _ExamSchedulePickerState extends State<ExamSchedulePicker> {
  late DateTime _day;
  List<Map<String, dynamic>> _items = [];
  String? _zone, _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    // These are civil calendar dates. Arithmetic must not change when the device crosses DST.
    _day = DateTime.utc(
        widget.initialDay.year, widget.initialDay.month, widget.initialDay.day);
    _fetch(_day);
  }

  String _ymd(DateTime day) => day.toIso8601String().substring(0, 10);

  Future<void> _fetch(DateTime day) async {
    if (_loading) return;
    final from = _ymd(day);
    final to = _ymd(day.add(const Duration(days: 6)));
    setState(() {
      _day = day;
      _loading = true;
      _error = null;
      _items = [];
    });
    try {
      final data = await widget.load(widget.cohortId, from, to);
      final zone = data['timeZone'];
      final raw = data['items'];
      if (zone is! String || zone.isEmpty || raw is! List) {
        throw const FormatException('استجابة الجدول غير صالحة');
      }
      final rows = <Map<String, dynamic>>[];
      for (final item in raw) {
        if (item is! Map ||
            item['cohortId'] != widget.cohortId ||
            item['sessionId'] is! String ||
            item['resourceId'] is! String ||
            item['date'] is! String ||
            item['startMinute'] is! int ||
            item['endMinute'] is! int) {
          throw const FormatException('بيانات حصة غير صالحة');
        }
        final row = Map<String, dynamic>.from(item);
        final date = row['date'] as String;
        final startMinute = row['startMinute'] as int,
            endMinute = row['endMinute'] as int;
        final start = DateTime.tryParse('${row['startAt']}'),
            end = DateTime.tryParse('${row['endAt']}');
        if (date.compareTo(from) < 0 ||
            date.compareTo(to) > 0 ||
            startMinute < 0 ||
            endMinute > 1440 ||
            startMinute >= endMinute ||
            start == null ||
            end == null ||
            !start.isUtc ||
            !end.isUtc ||
            !end.isAfter(start)) {
          throw const FormatException('وقت الحصة لا يطابق الفترة المطلوبة');
        }
        rows.add(row);
      }
      rows.sort(
          (a, b) => (a['startAt'] as String).compareTo(b['startAt'] as String));
      if (mounted) {
        setState(() {
          _items = rows;
          _zone = zone;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذرت قراءة حصص الشعبة. ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _chooseDay() async {
    final local = DateTime(_day.year, _day.month, _day.day);
    final picked = await showDatePicker(
        context: context,
        useRootNavigator: false,
        firstDate: DateTime(local.year - 25),
        lastDate: DateTime(local.year + 25, 12, 31),
        initialDate: local);
    if (picked != null && mounted) {
      await _fetch(DateTime.utc(picked.year, picked.month, picked.day));
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
          appBar: AcademyAppBar(title: const Text('حصص الشعبة')),
          body: SafeArea(
              child: Column(children: [
            Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        IconButton(
                            tooltip: 'سبعة أيام سابقة',
                            icon: const Icon(Icons.navigate_before),
                            onPressed: _loading
                                ? null
                                : () => _fetch(
                                    _day.subtract(const Duration(days: 7)))),
                        OutlinedButton.icon(
                            icon: const Icon(Icons.calendar_today),
                            onPressed: _loading ? null : _chooseDay,
                            label: Text(
                                '${_ymd(_day)} — ${_ymd(_day.add(const Duration(days: 6)))}')),
                        IconButton(
                            tooltip: 'سبعة أيام تالية',
                            icon: const Icon(Icons.navigate_next),
                            onPressed: _loading
                                ? null
                                : () =>
                                    _fetch(_day.add(const Duration(days: 7)))),
                      ]),
                  if (_zone != null) Text('توقيت الفصل الدراسي • $_zone'),
                ])),
            if (_loading) const LinearProgressIndicator(),
            Expanded(
                child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                  if (_error != null) ...[
                    Semantics(
                        liveRegion: true,
                        child: Text(_error!,
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error))),
                    TextButton(
                        onPressed: () => _fetch(_day),
                        child: const Text('إعادة المحاولة')),
                  ],
                  if (!_loading && _error == null && _items.isEmpty)
                    const HorizonInlineEmpty(
                        'لا توجد حصص متاحة في هذه الفترة.'),
                  for (final row in _items)
                    ListTile(
                        title: Text(
                            "${row['date']} • ${examSlotMinute(row['startMinute'] as int)} – ${examSlotMinute(row['endMinute'] as int)}"),
                        subtitle: Text(widget.roomTitles[row['resourceId']] ??
                            row['resourceId'] as String),
                        trailing: const Icon(Icons.chevron_left),
                        onTap: () => Navigator.pop(
                            context, {...row, 'timeZone': _zone})),
                ])),
          ]))));
}

String examSlotMinute(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';
