import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/dates.dart';
import '../../domain/goal.dart';
import '../../state/providers.dart';
import '../icons.dart';
import '../theme.dart';

/// Full-screen celebration shown the moment a goal is reached: a confetti
/// burst from both lower corners, a shower from above, and a card that
/// springs in with a ring drawing itself closed around the goal's icon.
class CelebrationOverlay extends ConsumerWidget {
  const CelebrationOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goal = ref.watch(celebrationProvider);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      child: goal == null
          ? const SizedBox.shrink()
          : _Celebration(
              key: ValueKey(goal.id),
              goal: goal,
              onDone: () => ref.read(celebrationProvider.notifier).dismiss(),
            ),
    );
  }
}

class _Celebration extends StatefulWidget {
  const _Celebration({super.key, required this.goal, required this.onDone});
  final Goal goal;
  final VoidCallback onDone;

  @override
  State<_Celebration> createState() => _CelebrationState();
}

class _CelebrationState extends State<_Celebration>
    with TickerProviderStateMixin {
  late final AnimationController _confetti = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 5200),
  );
  late final AnimationController _card = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  late final AnimationController _rays = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  );
  late final List<_Particle> _particles;
  bool _closing = false;

  void _close() {
    if (_closing) return;
    setState(() => _closing = true);
    widget.onDone();
  }

  @override
  void initState() {
    super.initState();
    _particles = _makeParticles(math.Random(widget.goal.id.hashCode));
    HapticFeedback.heavyImpact();
    Future.delayed(
      const Duration(milliseconds: 180),
      HapticFeedback.mediumImpact,
    );
    _confetti.forward();
    _card.forward();
    _rays.repeat();
  }

  @override
  void dispose() {
    _confetti.dispose();
    _card.dispose();
    _rays.dispose();
    super.dispose();
  }

  static List<_Particle> _makeParticles(math.Random r) {
    const colors = [
      Color(0xFF5B5BD6),
      Color(0xFFF5A524),
      Color(0xFF2B9A66),
      Color(0xFFE5484D),
      Color(0xFF3E9BEF),
      Color(0xFFEC5FA8),
      Color(0xFFFFD60A),
    ];
    final list = <_Particle>[];
    // Two cannons in the lower corners firing up and inward.
    for (var side = 0; side < 2; side++) {
      for (var i = 0; i < 80; i++) {
        final angle =
            (side == 0 ? -math.pi / 3.2 : -math.pi + math.pi / 3.2) +
            (r.nextDouble() - 0.5) * 0.9;
        final speed = 0.9 + r.nextDouble() * 1.1;
        list.add(
          _Particle(
            origin: Offset(side == 0 ? -0.02 : 1.02, 1.02),
            velocity: Offset(math.cos(angle), math.sin(angle)) * speed,
            color: colors[r.nextInt(colors.length)],
            size: 6 + r.nextDouble() * 7,
            spin: (r.nextDouble() - 0.5) * 18,
            phase: r.nextDouble() * math.pi * 2,
            delay: r.nextDouble() * 0.06,
            shape: r.nextInt(3),
            drag: 1.1 + r.nextDouble() * 0.9,
          ),
        );
      }
    }
    // A slower shower from the top keeps the screen alive afterwards.
    for (var i = 0; i < 70; i++) {
      list.add(
        _Particle(
          origin: Offset(r.nextDouble(), -0.05 - r.nextDouble() * 0.3),
          velocity: Offset(
            (r.nextDouble() - 0.5) * 0.15,
            0.12 + r.nextDouble() * 0.2,
          ),
          color: colors[r.nextInt(colors.length)],
          size: 5 + r.nextDouble() * 6,
          spin: (r.nextDouble() - 0.5) * 12,
          phase: r.nextDouble() * math.pi * 2,
          delay: 0.12 + r.nextDouble() * 0.3,
          shape: r.nextInt(3),
          drag: 0.2,
        ),
      );
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final goal = widget.goal;
    final tag = p.tag(goal.colorIndex);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final early = daysBetween(
      dateOnly(goal.achievedAt ?? DateTime.now()),
      goal.deadline,
    );
    final timing = early > 0
        ? '$early day${early == 1 ? '' : 's'} ahead of schedule'
        : early == 0
        ? 'Right on the deadline'
        : 'You got there in the end';

    final pop = CurvedAnimation(
      parent: _card,
      curve: const Interval(0, 0.55, curve: Curves.elasticOut),
    );
    final fade = CurvedAnimation(parent: _card, curve: const Interval(0, 0.2));
    final ring = CurvedAnimation(
      parent: _card,
      curve: const Interval(0.15, 0.7, curve: Curves.easeOutCubic),
    );
    final badge = CurvedAnimation(
      parent: _card,
      curve: const Interval(0.45, 1, curve: Curves.elasticOut),
    );
    final textIn = CurvedAnimation(
      parent: _card,
      curve: const Interval(0.5, 0.9, curve: Curves.easeOut),
    );

    return Semantics(
      liveRegion: true,
      label: 'Goal achieved: ${goal.title}',
      // While fading out, let taps through to the app underneath.
      child: IgnorePointer(
        ignoring: _closing,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _close,
          child: Stack(
            fit: StackFit.expand,
            children: [
              FadeTransition(
                opacity: fade,
                child: ColoredBox(color: Colors.black.withValues(alpha: 0.55)),
              ),
              Center(
                child: FadeTransition(
                  opacity: fade,
                  child: ScaleTransition(
                    scale: Tween(begin: 0.6, end: 1.0).animate(pop),
                    child: Container(
                      width: 340,
                      margin: const EdgeInsets.all(24),
                      padding: const EdgeInsets.fromLTRB(28, 34, 28, 24),
                      decoration: BoxDecoration(
                        color: p.raised,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: p.border),
                        boxShadow: [
                          BoxShadow(
                            color: tag.fg.withValues(alpha: 0.35),
                            blurRadius: 60,
                            spreadRadius: 4,
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox.square(
                            dimension: 150,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                if (!reduceMotion)
                                  RotationTransition(
                                    turns: _rays,
                                    child: FadeTransition(
                                      opacity: textIn,
                                      child: CustomPaint(
                                        size: const Size.square(150),
                                        painter: _RaysPainter(
                                          tag.fg.withValues(alpha: 0.16),
                                        ),
                                      ),
                                    ),
                                  ),
                                AnimatedBuilder(
                                  animation: ring,
                                  builder: (context, _) => CustomPaint(
                                    size: const Size.square(112),
                                    painter: _BurstRingPainter(
                                      ring.value,
                                      tag.fg,
                                      p.hover,
                                    ),
                                  ),
                                ),
                                ScaleTransition(
                                  scale: badge,
                                  child: Icon(
                                    goalIcon(goal.icon),
                                    size: 54,
                                    color: tag.fg,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          FadeTransition(
                            opacity: textIn,
                            child: SlideTransition(
                              position: Tween(
                                begin: const Offset(0, 0.25),
                                end: Offset.zero,
                              ).animate(textIn),
                              child: Column(
                                children: [
                                  Text(
                                    'GOAL ACHIEVED',
                                    style: context.text.labelSmall!.copyWith(
                                      color: tag.fg,
                                      letterSpacing: 1.6,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    goal.title,
                                    textAlign: TextAlign.center,
                                    style: context.text.headlineMedium,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    '${formatNumber(goal.progress)}'
                                    '${goal.unit.isEmpty ? '' : ' ${goal.unit}'} · $timing',
                                    textAlign: TextAlign.center,
                                    style: context.text.bodyMedium!.copyWith(
                                      color: p.muted,
                                    ),
                                  ),
                                  const SizedBox(height: 22),
                                  SizedBox(
                                    width: double.infinity,
                                    child: FilledButton(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: tag.fg,
                                      ),
                                      onPressed: _close,
                                      child: const Text('Keep going'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (!reduceMotion)
                IgnorePointer(
                  child: RepaintBoundary(
                    child: AnimatedBuilder(
                      animation: _confetti,
                      builder: (context, _) => CustomPaint(
                        painter: _ConfettiPainter(_particles, _confetti.value),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Particle {
  const _Particle({
    required this.origin,
    required this.velocity,
    required this.color,
    required this.size,
    required this.spin,
    required this.phase,
    required this.delay,
    required this.shape,
    required this.drag,
  });

  /// Start position and velocity in units of the screen size.
  final Offset origin;
  final Offset velocity;
  final Color color;
  final double size;
  final double spin;
  final double phase;
  final double delay;
  final int shape;
  final double drag;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.particles, this.progress);

  final List<_Particle> particles;
  final double progress;

  static const _seconds = 5.2;
  static const _gravity = 0.55;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final p in particles) {
      final t = (progress - p.delay) * _seconds;
      if (t <= 0) continue;
      // Velocity decays exponentially (air drag), then gravity takes over,
      // which gives the pop-then-flutter feel of real confetti.
      final k = p.drag;
      final decay = (1 - math.exp(-k * t)) / k;
      final x =
          p.origin.dx +
          p.velocity.dx * decay +
          0.012 * math.sin(p.phase + t * 3);
      final y =
          p.origin.dy +
          p.velocity.dy * decay +
          _gravity * 0.5 * t * t * 0.12 +
          0.05 * t;
      if (y > 1.1) continue;
      final opacity = ((1 - progress) * 4).clamp(0.0, 1.0);
      canvas.save();
      canvas.translate(x * size.width, y * size.height);
      canvas.rotate(p.phase + p.spin * t);
      // Squashing one axis over time fakes a 3D tumble.
      canvas.scale(1, math.cos(p.phase + t * 6).abs() * 0.8 + 0.2);
      paint.color = p.color.withValues(alpha: opacity);
      switch (p.shape) {
        case 0:
          canvas.drawRect(
            Rect.fromCenter(
              center: Offset.zero,
              width: p.size,
              height: p.size * 0.6,
            ),
            paint,
          );
        case 1:
          canvas.drawCircle(Offset.zero, p.size * 0.4, paint);
        default:
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset.zero,
                width: p.size * 1.6,
                height: p.size * 0.32,
              ),
              const Radius.circular(2),
            ),
            paint,
          );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.progress != progress;
}

class _BurstRingPainter extends CustomPainter {
  _BurstRingPainter(this.t, this.color, this.track);
  final double t;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(5);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, paint..color = track);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * t,
      false,
      paint..color = color,
    );
  }

  @override
  bool shouldRepaint(_BurstRingPainter old) => old.t != t;
}

class _RaysPainter extends CustomPainter {
  _RaysPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final paint = Paint()..color = color;
    const rays = 12;
    for (var i = 0; i < rays; i++) {
      final a = i * math.pi * 2 / rays;
      const half = math.pi / rays / 2.2;
      canvas.drawPath(
        Path()
          ..moveTo(c.dx, c.dy)
          ..lineTo(c.dx + r * math.cos(a - half), c.dy + r * math.sin(a - half))
          ..lineTo(c.dx + r * math.cos(a + half), c.dy + r * math.sin(a + half))
          ..close(),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_RaysPainter old) => old.color != color;
}
