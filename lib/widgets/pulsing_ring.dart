import 'package:flutter/material.dart';

/// Animated pulsing/blinking ring indicator for map markers.
class PulsingRing extends StatefulWidget {
  const PulsingRing({
    super.key,
    required this.color,
    this.size = 44,
    this.duration = const Duration(milliseconds: 950),
    this.child,
  });

  final Color color;
  final double size;
  final Duration duration;
  final Widget? child;

  @override
  State<PulsingRing> createState() => _PulsingRingState();
}

class _PulsingRingState extends State<PulsingRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration)
      ..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;
        final ringScale = 0.78 + (0.28 * t);
        final ringAlpha = 0.25 + (0.55 * (1.0 - t));
        return SizedBox(
          width: widget.size,
          height: widget.size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Transform.scale(
                scale: ringScale,
                child: Container(
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.color.withValues(alpha: ringAlpha * 0.35),
                    border: Border.all(
                      color: widget.color.withValues(alpha: ringAlpha),
                      width: 2.5,
                    ),
                  ),
                ),
              ),
              if (widget.child != null) widget.child!,
            ],
          ),
        );
      },
    );
  }
}
