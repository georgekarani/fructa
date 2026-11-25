import 'package:flutter/material.dart';

import '../motion/motion.dart';
import '../theme.dart';

/// Market-state marks shared by Today and the stocks screens, so "open" and
/// "closed" look the same everywhere: a solid pulsing dot while the NSE
/// trades, a hollow breathing ring while it rests.

/// Solid dot with a ring that pulses outwards. The LIVE mark.
class PulseDot extends StatefulWidget {
  const PulseDot({super.key, this.size = 7, this.color});

  final double size;

  /// Defaults to `c.up`.
  final Color? color;

  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot>
    with SingleTickerProviderStateMixin {
  // Created in initState, never lazily: a lazy controller first touched in
  // dispose() would look up TickerMode on a deactivated element.
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? context.c.up;
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final v = _pulse.value;
        return Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.45 * (1 - v)),
                spreadRadius: widget.size * v,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Hollow ring that slowly swells and fades. The CLOSED mark.
class BreathingRing extends StatefulWidget {
  const BreathingRing({super.key, this.size = 9, this.stroke = 2, this.color});

  final double size;
  final double stroke;

  /// Defaults to `c.muted`.
  final Color? color;

  @override
  State<BreathingRing> createState() => _BreathingRingState();
}

class _BreathingRingState extends State<BreathingRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breath;

  @override
  void initState() {
    super.initState();
    _breath = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _breath
        ..stop()
        ..value = 1;
    } else if (!_breath.isAnimating) {
      _breath.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? context.c.muted;
    final ring = Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: color, width: widget.stroke),
      ),
    );
    return AnimatedBuilder(
      animation: _breath,
      child: ring,
      builder: (context, child) {
        final v = Curves.easeInOut.transform(_breath.value);
        return Opacity(
          opacity: 0.55 + 0.45 * v,
          child: Transform.scale(scale: 0.82 + 0.26 * v, child: child),
        );
      },
    );
  }
}

/// Three small "z" letters that drift up and fade, once. Laid over the right
/// edge of a [BreathingRing] when the market is shut for the day. Text, not an
/// emoji: it is set in the app's own mono face and takes the faint token.
class DriftingZs extends StatefulWidget {
  const DriftingZs({super.key, required this.play});

  /// False renders nothing, so callers can gate it to once per app session.
  final bool play;

  @override
  State<DriftingZs> createState() => _DriftingZsState();
}

class _DriftingZsState extends State<DriftingZs>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drift;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _drift = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || !widget.play || reduceMotion(context)) return;
    _started = true;
    _drift.forward();
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_started) return const SizedBox.shrink();
    final faint = context.c.faint;

    // Each z starts 0.15 later than the one before and travels up and right.
    Widget z(int i, double size) {
      final start = i * 0.15;
      final v = Interval(
        start,
        start + 0.55,
        curve: Curves.easeOut,
      ).transform(_drift.value);
      final fade = v < 0.2 ? v / 0.2 : 1 - (v - 0.2) / 0.8;
      return Positioned(
        left: i * 5.0 + 12 * v,
        bottom: i * 4.0 + 16 * v,
        child: Opacity(
          opacity: (fade * 0.9).clamp(0.0, 1.0),
          child: Text(
            'z',
            style: TextStyle(
              color: faint,
              fontFamily: fructaFonts.mono,
              fontSize: size,
              fontWeight: FontWeight.w700,
              height: 1,
            ),
          ),
        ),
      );
    }

    return IgnorePointer(
      child: SizedBox(
        width: 40,
        height: 36,
        child: AnimatedBuilder(
          animation: _drift,
          builder: (context, _) => Stack(
            clipBehavior: Clip.none,
            children: [z(0, 9), z(1, 11), z(2, 13)],
          ),
        ),
      ),
    );
  }
}
