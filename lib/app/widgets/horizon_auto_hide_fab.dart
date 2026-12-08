import 'package:flutter/material.dart';

import 'horizon_motion_list.dart';

/// [HorizonAutoHideFab] around [fab], or null when there is no button, so a
/// `floatingActionButton: cond ? button : null` keeps working unchanged.
Widget? autoHideFab(Widget? fab) =>
    fab == null ? null : HorizonAutoHideFab(child: fab);

/// A floating button that steps aside while the reader scrolls down
/// (V6.207 phase 7).
///
/// A floating button stays over the content. On a phone it covered the last
/// lines of lists and empty-state messages. This one slides away as soon as
/// the screen is scrolled down, and comes back on any scroll up or at the
/// top, so whatever is under it can always be read. It listens to the
/// scroll notifications the enclosing [Scaffold] already gathers, so the
/// screen needs no controller. Reduced-motion settings skip the animation.
class HorizonAutoHideFab extends StatefulWidget {
  const HorizonAutoHideFab({super.key, required this.child});
  final Widget child;

  @override
  State<HorizonAutoHideFab> createState() => _HorizonAutoHideFabState();
}

class _HorizonAutoHideFabState extends State<HorizonAutoHideFab> {
  ScrollNotificationObserverState? _observer;
  bool _visible = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _observer?.removeListener(_onScroll);
    _observer = ScrollNotificationObserver.maybeOf(context);
    _observer?.addListener(_onScroll);
  }

  @override
  void dispose() {
    _observer?.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return;
    bool? next;
    final delta = n is ScrollUpdateNotification ? n.scrollDelta ?? 0 : 0.0;
    if (n.metrics.pixels <= n.metrics.minScrollExtent + 8) {
      next = true;
    } else if (delta > 2) {
      next = false;
    } else if (delta < -2) {
      next = true;
    }
    if (next != null && next != _visible && mounted) {
      setState(() => _visible = next!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = MotionScope.of(context);
    final duration = MediaQuery.of(context).disableAnimations || !prefs.enabled
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return IgnorePointer(
      ignoring: !_visible,
      child: AnimatedSlide(
        offset: _visible ? Offset.zero : const Offset(0, 1.6),
        duration: duration,
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
            opacity: _visible ? 1 : 0,
            duration: duration,
            child: ExcludeSemantics(excluding: !_visible, child: widget.child)),
      ),
    );
  }
}
