import 'package:flutter/material.dart';
import '../../../core/academy/academy_recommendation_policy.dart';

class FoundationRecommendationPolicyEditor extends StatefulWidget {
  final AcademyRecommendationPolicy policy;
  final bool busy;
  final Future<void> Function(bool, int, int, bool) onSave;
  const FoundationRecommendationPolicyEditor(
      {super.key,
      required this.policy,
      required this.busy,
      required this.onSave});
  @override
  State<FoundationRecommendationPolicyEditor> createState() => _EditorState();
}

class _EditorState extends State<FoundationRecommendationPolicyEditor> {
  late bool _enabled, _automatic;
  late int _daily, _days;
  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(
      covariant FoundationRecommendationPolicyEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.policy != widget.policy) _read();
  }

  void _read() {
    _enabled = widget.policy.enabled;
    _automatic = widget.policy.automaticAllowed;
    _daily = widget.policy.dailyStarts;
    _days = widget.policy.retentionDays;
  }

  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('مراجعة السياسة: ${widget.policy.revision}'),
            SwitchListTile(
                title: const Text('السماح بجولات المسح'),
                value: _enabled,
                onChanged:
                    widget.busy ? null : (v) => setState(() => _enabled = v)),
            SwitchListTile(
                title: const Text('السماح بالتشغيل الخلفي الاختياري'),
                value: _automatic,
                onChanged:
                    widget.busy ? null : (v) => setState(() => _automatic = v)),
            Text('الحد اليومي لبدء الجولات: $_daily'),
            Slider(
                value: _daily.toDouble(),
                min: 1,
                max: 10,
                divisions: 9,
                label: '$_daily',
                onChanged: widget.busy
                    ? null
                    : (v) => setState(() => _daily = v.round())),
            Text('الاحتفاظ بنتائج الجولة الجديدة: $_days يومًا'),
            Slider(
                value: _days.toDouble(),
                min: 1,
                max: 30,
                divisions: 29,
                label: '$_days',
                onChanged: widget.busy
                    ? null
                    : (v) => setState(() => _days = v.round())),
            FilledButton(
                onPressed: widget.busy
                    ? null
                    : () => widget.onSave(_enabled, _daily, _days, _automatic),
                child: const Text('حفظ السياسة'))
          ])));
}
