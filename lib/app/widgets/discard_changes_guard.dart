import 'package:flutter/material.dart';

/// Protects a form (usually a dialog) from losing typed text by accident.
///
/// While any of [controllers] differs from its text when the guard was
/// created (or [isDirty] reports a change), a back gesture or a tap outside
/// the dialog asks before discarding. Buttons that call `Navigator.pop`
/// directly (Save, Cancel) are not intercepted: they are deliberate.
class DiscardChangesGuard extends StatefulWidget {
  const DiscardChangesGuard(
      {super.key,
      required this.controllers,
      required this.child,
      this.isDirty});

  final List<TextEditingController> controllers;
  final bool Function()? isDirty;
  final Widget child;

  /// The confirmation shown before unsaved text is discarded.
  static Future<bool> confirmDiscard(BuildContext context) async =>
      await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
                icon: const Icon(Icons.edit_off_outlined),
                title: const Text('تجاهل التغييرات؟'),
                content: const Text(
                    'كتبت بيانات لم تُحفظ بعد. إذا خرجت الآن فلن تُحفظ.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: const Text('متابعة التحرير')),
                  FilledButton.tonal(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: const Text('تجاهل والخروج')),
                ],
              )) ==
      true;

  @override
  State<DiscardChangesGuard> createState() => _DiscardChangesGuardState();
}

class _DiscardChangesGuardState extends State<DiscardChangesGuard> {
  late final List<String> _initial = [
    for (final c in widget.controllers) c.text
  ];
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    for (final c in widget.controllers) {
      c.addListener(_check);
    }
  }

  @override
  void dispose() {
    for (final c in widget.controllers) {
      c.removeListener(_check);
    }
    super.dispose();
  }

  bool get _changed {
    if (widget.isDirty?.call() == true) return true;
    for (var i = 0; i < widget.controllers.length; i++) {
      if (widget.controllers[i].text != _initial[i]) return true;
    }
    return false;
  }

  void _check() {
    final dirty = _changed;
    if (dirty != _dirty && mounted) setState(() => _dirty = dirty);
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
      canPop: !_dirty && widget.isDirty?.call() != true,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await DiscardChangesGuard.confirmDiscard(context) && mounted) {
          navigator.pop(result);
        }
      },
      child: widget.child);
}
