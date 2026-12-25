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

/// Signature StudyJack branded loader:
/// - New purple "J" graduation-cap logo inside a rounded tile
/// - Smooth rotating dual-tone gradient orbit arc (`#7C3AED` → `#38A3C7`)
/// - Gentle breathing halo glow & clean reduced-motion fallback
class StudyJackLoader extends StatefulWidget {
  final Color? color;
  final double size;

  const StudyJackLoader({
    super.key,
    this.color,
    this.size = 76,
  });

  @override
  State<StudyJackLoader> createState() => _StudyJackLoaderState();
}

class _StudyJackLoaderState extends State<StudyJackLoader> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.color ?? const Color(0xFF38A3C7);
    const violet = Color(0xFF7C3AED);
    final disable = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final logoSize = widget.size * 0.56;

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (!disable)
            AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final angle = _controller.value * 6.283185307179586;
                final pulse = 0.5 + 0.5 * (1 - (2 * (_controller.value - 0.5)).abs());
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    Transform.scale(
                      scale: 0.92 + (pulse * 0.14),
                      child: Container(
                        width: widget.size,
                        height: widget.size,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              violet.withValues(alpha: 0.20 + pulse * 0.08),
                              accent.withValues(alpha: 0.05),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                    Transform.rotate(
                      angle: angle,
                      child: CustomPaint(
                        size: Size.square(widget.size * 0.88),
                        painter: _OrbitArcPainter(
                          primary: accent,
                          secondary: violet,
                          strokeWidth: 3.2,
                        ),
                      ),
                    ),
                    Transform.rotate(
                      angle: -angle * 0.65,
                      child: CustomPaint(
                        size: Size.square(widget.size * 0.72),
                        painter: _OrbitArcPainter(
                          primary: violet.withValues(alpha: 0.45),
                          secondary: accent.withValues(alpha: 0.25),
                          strokeWidth: 1.8,
                          sweepRadians: 2.1,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          Container(
            width: logoSize,
            height: logoSize,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(logoSize * 0.28),
              boxShadow: [
                BoxShadow(
                  color: violet.withValues(alpha: 0.34),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Image.asset(
              'assets/images/studyjack_logo.png',
              fit: BoxFit.cover,
              filterQuality: FilterQuality.high,
            ),
          ),
        ],
      ),
    );
  }
}

class _OrbitArcPainter extends CustomPainter {
  final Color primary;
  final Color secondary;
  final double strokeWidth;
  final double sweepRadians;

  const _OrbitArcPainter({
    required this.primary,
    required this.secondary,
    this.strokeWidth = 3.0,
    this.sweepRadians = 3.9,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: 6.283185307179586,
        colors: [
          Colors.transparent,
          secondary.withValues(alpha: 0.55),
          primary,
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(rect);

    canvas.drawArc(
      rect.deflate(strokeWidth),
      0,
      sweepRadians,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _OrbitArcPainter oldDelegate) =>
      oldDelegate.primary != primary ||
      oldDelegate.secondary != secondary ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.sweepRadians != sweepRadians;
}

/// Animated three-dot wave indicator paired beneath the loader label.
class _AnimatedLoaderDots extends StatefulWidget {
  final Color color;
  const _AnimatedLoaderDots({required this.color});

  @override
  State<_AnimatedLoaderDots> createState() => _AnimatedLoaderDotsState();
}

class _AnimatedLoaderDotsState extends State<_AnimatedLoaderDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return const SizedBox.shrink();
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final phase = (_controller.value + i * 0.22) % 1.0;
            final wave = 1.0 - (2.0 * (phase - 0.5)).abs();
            final opacity = 0.28 + (wave * 0.72);
            final dy = -wave * 3.5;
            return Transform.translate(
              offset: Offset(0, dy),
              child: Container(
                width: 5.5,
                height: 5.5,
                margin: const EdgeInsets.symmetric(horizontal: 2.8),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color.withValues(alpha: opacity),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

/// Backwards-compatible alias pointing to the upgraded [StudyJackLoader].
class PulsingRing extends StatelessWidget {
  final Color color;
  final double size;

  const PulsingRing({
    super.key,
    required this.color,
    this.size = 76,
  });

  @override
  Widget build(BuildContext context) => StudyJackLoader(color: color, size: size);
}

/// Reusable animated dots exported for [AppLoading].
class LoaderDots extends StatelessWidget {
  final Color color;
  const LoaderDots({super.key, required this.color});

  @override
  Widget build(BuildContext context) => _AnimatedLoaderDots(color: color);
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

