import 'package:flutter/material.dart';

import 'horizon_motion_list.dart';

/// Color picker: a hex box, hue / saturation / brightness sliders and presets.
/// Every change is reported at once through [onChanged], so the app previews
/// the color live while the sheet is open.
class HorizonColorPicker extends StatefulWidget {
  const HorizonColorPicker(
      {super.key,
      required this.title,
      required this.initial,
      required this.onChanged,
      this.presets = const []});

  final String title;
  final Color initial;
  final ValueChanged<Color> onChanged;
  final List<Color> presets;

  /// Six uppercase hex digits without '#', for example 7952E8.
  static String hexOf(Color color) => (color.toARGB32() & 0xFFFFFF)
      .toRadixString(16)
      .padLeft(6, '0')
      .toUpperCase();

  /// Accepts six hex digits, with or without '#', or the three-digit shorthand.
  /// Returns null for anything else, so callers can show a clear message.
  static Color? parseHex(String input) {
    var value = input.trim().replaceAll('#', '');
    if (RegExp(r'^[0-9a-fA-F]{3}$').hasMatch(value)) {
      value = value.split('').map((c) => '$c$c').join();
    }
    if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(value)) return null;
    return Color(int.parse('FF$value', radix: 16));
  }

  @override
  State<HorizonColorPicker> createState() => _HorizonColorPickerState();
}

class _HorizonColorPickerState extends State<HorizonColorPicker> {
  late HSVColor _hsv;
  late final TextEditingController _hex;
  String? _error;

  @override
  void initState() {
    super.initState();
    _hsv = HSVColor.fromColor(widget.initial);
    _hex =
        TextEditingController(text: HorizonColorPicker.hexOf(widget.initial));
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _setHsv(HSVColor next) {
    setState(() {
      _hsv = next;
      _error = null;
      _hex.text = HorizonColorPicker.hexOf(next.toColor());
    });
    widget.onChanged(next.toColor());
  }

  void _onHexChanged(String text) {
    final parsed = HorizonColorPicker.parseHex(text);
    if (parsed == null) {
      setState(() => _error = 'أدخل 6 خانات HEX، مثل 7952E8');
      return;
    }
    setState(() {
      _hsv = HSVColor.fromColor(parsed);
      _error = null;
    });
    widget.onChanged(parsed);
  }

  Widget _slider(String label, double value, double max,
          ValueChanged<double> onChanged) =>
      Row(children: [
        SizedBox(width: 64, child: Text(label)),
        Expanded(
            child: Slider(
                value: value.clamp(0.0, max).toDouble(),
                min: 0,
                max: max,
                onChanged: onChanged)),
      ]);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = _hsv.toColor();
    return SafeArea(
        child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.title,
                      style: theme.textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 14),
                  Row(children: [
                    Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: theme.colorScheme.outlineVariant))),
                    const SizedBox(width: 14),
                    Expanded(
                        child: TextField(
                            controller: _hex,
                            maxLength: 7,
                            textDirection: TextDirection.ltr,
                            textCapitalization: TextCapitalization.characters,
                            decoration: InputDecoration(
                                labelText: 'كود HEX',
                                prefixText: '#',
                                counterText: '',
                                errorText: _error),
                            onChanged: _onHexChanged)),
                  ]),
                  const SizedBox(height: 14),
                  _slider('الدرجة', _hsv.hue, 359.9,
                      (v) => _setHsv(_hsv.withHue(v))),
                  _slider('التشبع', _hsv.saturation, 1,
                      (v) => _setHsv(_hsv.withSaturation(v))),
                  _slider('السطوع', _hsv.value, 1,
                      (v) => _setHsv(_hsv.withValue(v))),
                  if (widget.presets.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(spacing: 10, runSpacing: 10, children: [
                      for (final preset in widget.presets)
                        InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => _setHsv(HSVColor.fromColor(preset)),
                            child: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                    color: preset,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                        width: 2,
                                        color: preset.toARGB32() ==
                                                color.toARGB32()
                                            ? theme.colorScheme.onSurface
                                            : Colors.transparent))))
                    ]),
                  ],
                  const SizedBox(height: 18),
                  Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: FilledButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('تم'))),
                ])));
  }
}

/// Opens the picker in the shared motion-aware sheet. Changes apply live.
Future<void> horizonPickColor(
        {required BuildContext context,
        required String title,
        required Color initial,
        required ValueChanged<Color> onChanged,
        List<Color> presets = const []}) =>
    horizonShowBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        useSafeArea: true,
        builder: (_) => HorizonColorPicker(
            title: title,
            initial: initial,
            onChanged: onChanged,
            presets: presets));
