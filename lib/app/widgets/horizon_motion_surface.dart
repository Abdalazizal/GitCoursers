import 'package:flutter/material.dart';
import 'timed_tooltip.dart';
import '../performance_profile.dart';

/// Responsive hover/focus microinteraction. This widget is decorative and
/// cannot change the navigation action or input's semantic hit target.
class HorizonMotionSurface extends StatefulWidget {
  const HorizonMotionSurface(
      {super.key,
      required this.child,
      required this.accent,
      required this.radius,
      this.motion = true,
      this.tooltip});
  final Widget child;
  final Color accent;
  final double radius;
  final bool motion;
  final String? tooltip;
  @override
  State<HorizonMotionSurface> createState() => _HorizonMotionSurfaceState();
}

class _HorizonMotionSurfaceState extends State<HorizonMotionSurface> {
  bool hovered = false;
  @override
  Widget build(BuildContext context) {
    final animate = widget.motion &&
        !MediaQuery.disableAnimationsOf(context) &&
        PerformanceScope.of(context).animateHover;
    final active = hovered && animate;
    final color = widget.accent;
    final body = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (animate) setState(() => hovered = true);
      },
      onExit: (_) {
        if (animate && hovered) setState(() => hovered = false);
      },
      child: AnimatedScale(
        scale: active ? 1.012 : 1,
        duration: animate ? const Duration(milliseconds: 150) : Duration.zero,
        curve: Curves.easeOutCubic,
        child: AnimatedContainer(
          duration: animate ? const Duration(milliseconds: 150) : Duration.zero,
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(0, active ? -3 : 0, 0),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            boxShadow: active
                ? [
                    BoxShadow(
                        color: color.withValues(alpha: .17),
                        blurRadius: 17,
                        spreadRadius: .4,
                        offset: const Offset(0, 6))
                  ]
                : [],
          ),
          child: widget.child,
        ),
      ),
    );
    final tooltip = widget.tooltip;
    return tooltip == null || tooltip.isEmpty
        ? body
        : TimedTooltip(
            message: tooltip,
            waitDuration: const Duration(milliseconds: 350),
            child: body);
  }
}
