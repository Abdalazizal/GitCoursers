import 'package:flutter/material.dart';

/// Date entry by picking, not typing (Material date picker).
///
/// The controller still holds `YYYY-MM-DD`, so the screens' existing
/// validation, saved records and cloud payloads are unchanged; the user just
/// never has to type that format. Optional dates get a clear button.
class AcademyDateField extends StatelessWidget {
  const AcademyDateField(
      {super.key,
      required this.controller,
      required this.label,
      this.helperText,
      this.decoration,
      this.firstDate,
      this.lastDate,
      this.enabled = true,
      this.onChanged});

  final TextEditingController controller;
  final String label;
  final String? helperText;

  /// Extra decoration (icons, error text); label, hint and suffix are set here.
  final InputDecoration? decoration;
  final DateTime? firstDate, lastDate;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  /// Labels written for typing (`'البداية YYYY-MM-DD'`) name a date field.
  static bool isDateLabel(String label) => label.contains('YYYY-MM-DD');

  /// The label without the typing format and the punctuation around it.
  static String cleanLabel(String label) => label
      .replaceAll(RegExp(r'\s*[(:—-]?\s*YYYY-MM-DD\s*\)?'), ' ')
      .replaceAll(RegExp(r'\(\s*\)'), '')
      .replaceAll(RegExp(r'\s{2,}'), ' ')
      .trim();

  static String format(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  static DateTime? parse(String text) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text.trim());
    if (match == null) return null;
    final value = DateTime(int.parse(match.group(1)!),
        int.parse(match.group(2)!), int.parse(match.group(3)!));
    return format(value) == text.trim() ? value : null;
  }

  Future<void> _pick(BuildContext context) async {
    final first = firstDate ?? DateTime(2000);
    final last = lastDate ?? DateTime(2100, 12, 31);
    var initial = parse(controller.text) ?? DateTime.now();
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;
    final picked = await showDatePicker(
        context: context,
        initialDate: initial,
        firstDate: first,
        lastDate: last,
        helpText: label);
    if (picked == null) return;
    controller.text = format(picked);
    onChanged?.call(controller.text);
  }

  void _clear() {
    controller.clear();
    onChanged?.call('');
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, _) => TextField(
          controller: controller,
          readOnly: true,
          enabled: enabled,
          onTap: enabled ? () => _pick(context) : null,
          decoration: (decoration ?? const InputDecoration()).copyWith(
              labelText: label,
              hintText: 'اختر التاريخ',
              helperText: helperText ?? decoration?.helperText,
              suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
                if (value.text.isNotEmpty && enabled)
                  IconButton(
                      tooltip: 'مسح التاريخ',
                      onPressed: _clear,
                      icon: const Icon(Icons.close_rounded)),
                IconButton(
                    tooltip: 'اختيار التاريخ',
                    onPressed: enabled ? () => _pick(context) : null,
                    icon: const Icon(Icons.calendar_month_outlined)),
              ]))));
}

/// [AcademyDateField] for forms that keep the value themselves
/// (`initialValue` + `onChanged`) rather than a controller.
class AcademyDateValueField extends StatefulWidget {
  const AcademyDateValueField(
      {super.key,
      required this.initialValue,
      required this.label,
      required this.onChanged,
      this.helperText});
  final String initialValue;
  final String label;
  final String? helperText;
  final ValueChanged<String> onChanged;

  @override
  State<AcademyDateValueField> createState() => _AcademyDateValueFieldState();
}

class _AcademyDateValueFieldState extends State<AcademyDateValueField> {
  late final controller = TextEditingController(text: widget.initialValue);

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AcademyDateField(
      controller: controller,
      label: widget.label,
      helperText: widget.helperText,
      onChanged: widget.onChanged);
}
