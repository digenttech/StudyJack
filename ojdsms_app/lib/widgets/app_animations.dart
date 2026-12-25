import 'package:flutter/material.dart';

/// Shared motion curves and durations so the whole app feels cohesive and responsive.
class AppMotion {
  static const Duration fast = Duration(milliseconds: 160);
  static const Duration medium = Duration(milliseconds: 260);
  static const Duration slow = Duration(milliseconds: 380);
  static const Curve enterCurve = Curves.easeOutCubic;
  static const Curve exitCurve = Curves.easeInCubic;
  static const Curve springCurve = Curves.easeOutBack;
}

/// Gently fades and slides a widget upward on mount (staggerable by [index]).
/// Respects system reduced-motion settings automatically.
class FadeSlideEntrance extends StatelessWidget {
  final Widget child;
  final int index;
  final Duration duration;
  final double offsetY;
  final int maxStaggerIndex;

  const FadeSlideEntrance({
    super.key,
    required this.child,
    this.index = 0,
    this.duration = const Duration(milliseconds: 320),
    this.offsetY = 14,
    this.maxStaggerIndex = 8,
  });

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return child;
    }
    final clamped = index.clamp(0, maxStaggerIndex);
    final totalMs = duration.inMilliseconds + (clamped * 35);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: totalMs),
      curve: Interval(
        (clamped * 35) / totalMs,
        1.0,
        curve: AppMotion.enterCurve,
      ),
      child: child,
      builder: (context, value, child) {
        return Opacity(
          opacity: value.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1 - value) * offsetY),
            child: child,
          ),
        );
      },
    );
  }
}

/// Subtle tactile scale-down feedback on tap for interactive cards and pills.
class AnimatedPressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final BorderRadius? borderRadius;
  final double pressedScale;

  const AnimatedPressable({
    super.key,
    required this.child,
    this.onTap,
    this.borderRadius,
    this.pressedScale = 0.975,
  });

  @override
  State<AnimatedPressable> createState() => _AnimatedPressableState();
}

class _AnimatedPressableState extends State<AnimatedPressable> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onTap == null) return widget.child;
    final disable = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return AnimatedScale(
      scale: (_pressed && !disable) ? widget.pressedScale : 1.0,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOutCubic,
      child: Material(
        color: Colors.transparent,
        borderRadius: widget.borderRadius,
        child: InkWell(
          borderRadius: widget.borderRadius,
          onTap: widget.onTap,
          onTapDown: (_) => _setPressed(true),
          onTapUp: (_) => _setPressed(false),
          onTapCancel: () => _setPressed(false),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Opens a modal dialog with a smooth fade + subtle scale + upward slide animation.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color barrierColor = const Color(0x99050B14),
}) {
  final disable = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: barrierColor,
    transitionDuration: disable ? Duration.zero : const Duration(milliseconds: 240),
    pageBuilder: (ctx, animation, secondaryAnimation) => builder(ctx),
    transitionBuilder: (ctx, animation, secondaryAnimation, child) {
      if (disable) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: SlideTransition(
            position: Tween<Offset>(begin: const Offset(0, 0.03), end: Offset.zero).animate(curved),
            child: child,
          ),
        ),
      );
    },
  );
}

/// Smooth breathing pulse loader accent.
class PulsingRing extends StatefulWidget {
  final Color color;
  final double size;

  const PulsingRing({
    super.key,
    required this.color,
    this.size = 46,
  });

  @override
  State<PulsingRing> createState() => _PulsingRingState();
}

class _PulsingRingState extends State<PulsingRing> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = Curves.easeInOut.transform(_controller.value);
              return Transform.scale(
                scale: 0.78 + (t * 0.28),
                child: Container(
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.color.withValues(alpha: 0.14 - (t * 0.08)),
                  ),
                ),
              );
            },
          ),
          SizedBox(
            width: widget.size * 0.62,
            height: widget.size * 0.62,
            child: CircularProgressIndicator(strokeWidth: 2.8, color: widget.color),
          ),
        ],
      ),
    );
  }
}

/// Animates numeric counters gracefully while keeping currency/formatting crisp.
class AnimatedMetricText extends StatelessWidget {
  final num value;
  final String Function(num) formatter;
  final TextStyle? style;
  final int maxLines;

  const AnimatedMetricText({
    super.key,
    required this.value,
    required this.formatter,
    this.style,
    this.maxLines = 1,
  });

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return Text(formatter(value), maxLines: maxLines, overflow: TextOverflow.ellipsis, style: style);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value.toDouble()),
      duration: const Duration(milliseconds: 520),
      curve: Curves.easeOutCubic,
      builder: (context, val, _) {
        final display = value is int ? val.round() : val;
        return Text(
          formatter(display),
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
          style: style,
        );
      },
    );
  }
}

