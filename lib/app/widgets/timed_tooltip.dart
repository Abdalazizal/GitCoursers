import 'dart:async';
import 'package:flutter/material.dart';

/// Hover hints that automatically disappear while the pointer is still over
/// the element. They reset on the next hover; no overlay can linger across a
/// route change. Keyboard long-press tooltip is still available via Tooltip.
class TimedTooltip extends StatefulWidget {
  const TimedTooltip(
      {super.key,
      required this.message,
      required this.child,
      this.waitDuration = const Duration(milliseconds: 420),
      this.visibleFor = const Duration(milliseconds: 1750)});
  final String message;
  final Widget child;
  final Duration waitDuration, visibleFor;

  @override
  State<TimedTooltip> createState() => _TimedTooltipState();
}

class _TimedTooltipState extends State<TimedTooltip> {
  Timer? _expiry;
  bool _visible = true;

  @override
  void dispose() {
    _expiry?.cancel();
    super.dispose();
  }

  void _enter(PointerEvent event) {
    _expiry?.cancel();
    if (!_visible) setState(() => _visible = true);
    _expiry = Timer(widget.waitDuration + widget.visibleFor, () {
      if (mounted) setState(() => _visible = false);
    });
  }

  void _exit(PointerEvent event) {
    _expiry?.cancel();
    if (mounted && !_visible) setState(() => _visible = true);
  }

  // MergeSemantics folds the tooltip into the wrapped button's own node, so
  // screen readers announce the button with its description (V6.207).
  @override
  Widget build(BuildContext context) => MergeSemantics(
      child: MouseRegion(
          onEnter: _enter,
          onExit: _exit,
          child: TooltipVisibility(
              visible: _visible,
              child: Tooltip(
                  message: widget.message,
                  waitDuration: widget.waitDuration,
                  showDuration: widget.visibleFor,
                  child: widget.child))));
}
