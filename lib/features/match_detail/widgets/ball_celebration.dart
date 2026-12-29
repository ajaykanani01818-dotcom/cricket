import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/motion/motion.dart';
import '../../../core/sound/match_sounds.dart';
import '../../../core/theme/app_theme.dart';

/// Full-screen, tap-through celebration for a genuinely new boundary or
/// wicket (never on first load or catch-up; the screen decides).
///
/// FOUR: confetti cannons from both bottom corners, a warm glow, the
/// "BOUNDARY / FOUR!" badge pops in with a shine sweep.
/// SIX: three firework bursts with spark trails, a shockwave ring, a gold
/// "MAXIMUM / SIX!" badge.
/// OUT: a ball hits the stumps, bails fly, stumps tilt; the dark
/// "WICKET / OUT!" badge slams in and shakes under a vignette.
/// Reduced motion: the badge just fades in and out, no particles.
class BallCelebration extends StatefulWidget {
  const BallCelebration({super.key, required this.moment, required this.onDone});

  final BallMoment moment;
  final VoidCallback onDone;

  static Duration durationOf(BallMoment m) => switch (m) {
    BallMoment.four => const Duration(milliseconds: 3400),
    BallMoment.six => const Duration(milliseconds: 4400),
    BallMoment.wicket => const Duration(milliseconds: 3800),
  };

  @override
  State<BallCelebration> createState() => _BallCelebrationState();
}

/// Gold used for the SIX badge and sparks (decorative only).
const _gold = Color(0xFFFFC94D);

/// The OUT badge and vignette stay dark in both themes (the theme's ink is
/// light in dark mode, which would turn the drama into a grey haze).
const _night = Color(0xFF15110E);
const _ember = Color(0xFFFF9A3C); // brand orange for text on dark

/// Cricket-ball leather and stump wood for the wicket scene.
const _leather = Color(0xFF8E1B1B);
const _wood = Color(0xFFF1DEB4);

class _BallCelebrationState extends State<BallCelebration> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: BallCelebration.durationOf(widget.moment));
  final _rnd = math.Random();
  late final List<_Paper> _papers = widget.moment == BallMoment.four ? _makePapers() : const [];
  late final List<_Burst> _bursts = widget.moment == BallMoment.six ? _makeBursts() : const [];
  bool _started = false;

  List<_Paper> _makePapers() => [
    for (var i = 0; i < 70; i++)
      _Paper(
        left: i.isEven,
        // Fire up and inwards, fanned between ~55° and ~80° from the floor.
        angle: (55 + _rnd.nextDouble() * 25) * math.pi / 180,
        speed: 0.9 + _rnd.nextDouble() * 0.55,
        delay: _rnd.nextDouble() * 0.12,
        size: 6 + _rnd.nextDouble() * 6,
        spin: 4 + _rnd.nextDouble() * 10,
        flip: 3 + _rnd.nextDouble() * 8,
        colorIndex: _rnd.nextInt(4),
        round: _rnd.nextInt(4) == 0,
      ),
  ];

  List<_Burst> _makeBursts() {
    _Burst burst(Offset at, double start, double reach) => _Burst(
      at: at,
      start: start,
      reach: reach,
      sparks: [
        for (var i = 0; i < 38; i++)
          _Spark(
            angle: i / 38 * 2 * math.pi + (_rnd.nextDouble() - 0.5) * 0.18,
            speed: 0.75 + _rnd.nextDouble() * 0.35,
            colorIndex: _rnd.nextInt(3),
          ),
      ],
    );
    return [
      burst(const Offset(0.5, 0.40), 0.00, 0.42),
      burst(const Offset(0.22, 0.24), 0.16, 0.30),
      burst(const Offset(0.78, 0.30), 0.28, 0.32),
    ];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _c.forward().whenComplete(() {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final reduced = Motion.reducedOf(context);
    final m = widget.moment;
    final (label, over) = switch (m) {
      BallMoment.four => ('FOUR!', 'BOUNDARY'),
      BallMoment.six => ('SIX!', 'MAXIMUM'),
      BallMoment.wicket => ('OUT!', 'WICKET'),
    };
    final confetti = [p.brand, _gold, p.ink, Colors.white];
    final sparks = [_gold, p.brand, Colors.white];

    return IgnorePointer(
      child: Semantics(
        liveRegion: true,
        label: switch (m) {
          BallMoment.four => 'Four',
          BallMoment.six => 'Six',
          BallMoment.wicket => 'Wicket',
        },
        child: AnimatedBuilder(
          key: ValueKey('match_detail_celebration_${m.name}'),
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            // Whole overlay: quick in, hold, out over the last 20 %.
            final fade = t > 0.8 ? (1 - t) / 0.2 : 1.0;
            final layers = <Widget>[];

            if (!reduced) {
              layers.add(CustomPaint(
                painter: _BackdropPainter(
                  t: t,
                  color: m == BallMoment.wicket ? Colors.black : p.brand,
                  vignette: m == BallMoment.wicket,
                ),
              ));
              switch (m) {
                case BallMoment.four:
                  layers.add(CustomPaint(painter: _CannonPainter(_papers, t, confetti)));
                case BallMoment.six:
                  layers.add(CustomPaint(painter: _FireworksPainter(_bursts, t, sparks)));
                  layers.add(CustomPaint(painter: _RingPainter(t, _gold)));
                case BallMoment.wicket:
                  layers.add(CustomPaint(painter: _StumpsPainter(t)));
              }
            }
            layers.add(Align(
              alignment: const Alignment(0, -0.12),
              child: Opacity(
                opacity: _badgeOpacity(t, reduced),
                child: _transformBadge(
                  t,
                  reduced,
                  _Badge(
                    moment: m,
                    label: label,
                    over: over,
                    shine: reduced ? null : ((t - 0.18) / 0.35).clamp(0.0, 1.0),
                  ),
                ),
              ),
            ));
            return Opacity(opacity: fade.clamp(0.0, 1.0), child: Stack(fit: StackFit.expand, children: layers));
          },
        ),
      ),
    );
  }

  /// OUT waits for the ball to hit the stumps before the badge lands.
  double get _impact => widget.moment == BallMoment.wicket ? 0.16 : 0.0;

  double _badgeOpacity(double t, bool reduced) {
    if (reduced) return t < 0.1 ? t / 0.1 : 1;
    final k = t - _impact;
    if (k <= 0) return 0;
    return (k / 0.05).clamp(0.0, 1.0);
  }

  Widget _transformBadge(double t, bool reduced, Widget child) {
    if (reduced) return child;
    final k = math.max(0.0, t - _impact);
    double scale, angle = 0, dx = 0;
    switch (widget.moment) {
      case BallMoment.four:
        scale = 0.3 + 0.7 * Curves.elasticOut.transform((k / 0.38).clamp(0.0, 1.0));
      case BallMoment.six:
        final e = Curves.elasticOut.transform((k / 0.42).clamp(0.0, 1.0));
        scale = 0.1 + 0.9 * e;
        angle = (1 - e) * -0.25;
      case BallMoment.wicket:
        // Slam: from big to size fast, then a decaying shake.
        final s = Curves.easeIn.transform((k / 0.09).clamp(0.0, 1.0));
        scale = 2.1 - 1.1 * s;
        if (k > 0.09 && k < 0.4) dx = math.sin((k - 0.09) * 80) * 12 * (1 - (k - 0.09) / 0.31);
    }
    // A gentle grow while it fades out.
    if (t > 0.8) scale *= 1 + (t - 0.8) * 0.4;
    return Transform.translate(
      offset: Offset(dx, 0),
      child: Transform.rotate(angle: angle, child: Transform.scale(scale: scale, child: child)),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.moment, required this.label, required this.over, this.shine});
  final BallMoment moment;
  final String label;
  final String over;

  /// Shine sweep progress 0..1 (null: no shine).
  final double? shine;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isWicket = moment == BallMoment.wicket;
    final isSix = moment == BallMoment.six;
    // Dark ink on orange / gold (white on orange fails contrast).
    final fg = isWicket ? Colors.white : p.onBrand;
    final decoration = BoxDecoration(
      color: isWicket ? _night : null,
      gradient: isWicket
          ? null
          : LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isSix ? [_gold, p.brand] : [Color.lerp(p.brand, _gold, 0.35)!, p.brand],
            ),
      borderRadius: BorderRadius.circular(Radii.card + 8),
      border: Border.all(color: isWicket ? _ember.withValues(alpha: 0.55) : Colors.white.withValues(alpha: 0.45), width: 2),
      boxShadow: [
        BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 28, offset: const Offset(0, 10)),
        if (!isWicket) BoxShadow(color: p.brand.withValues(alpha: 0.45), blurRadius: 40, spreadRadius: 4),
      ],
    );
    Widget badge = Container(
      padding: EdgeInsets.fromLTRB(isSix ? 36 : 30, 10, isSix ? 36 : 30, 14),
      decoration: decoration,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(
          over,
          textScaler: TextScaler.noScaling,
          style: AppFont.style(size: 13, weight: FontWeight.w800, color: isWicket ? _ember : fg.withValues(alpha: 0.8), height: 1.2).copyWith(letterSpacing: 3),
        ),
        Text(
          label,
          textScaler: TextScaler.noScaling,
          style: AppFont.style(size: isSix ? 60 : 50, weight: FontWeight.w900, color: fg, height: 1.0),
        ),
      ]),
    );
    final s = shine;
    if (s != null && s > 0 && s < 1) {
      badge = ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (rect) {
          final x = -0.6 + s * 2.2;
          return LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            stops: [(x - 0.18).clamp(0.0, 1.0), x.clamp(0.0, 1.0), (x + 0.18).clamp(0.0, 1.0)],
            colors: [Colors.transparent, Colors.white.withValues(alpha: isWicket ? 0.18 : 0.55), Colors.transparent],
          ).createShader(rect);
        },
        child: badge,
      );
    }
    return badge;
  }
}

// ─────────────────────────── backdrop ───────────────────────────

class _BackdropPainter extends CustomPainter {
  _BackdropPainter({required this.t, required this.color, required this.vignette});
  final double t;
  final Color color;
  final bool vignette;

  @override
  void paint(Canvas canvas, Size size) {
    final rise = (t / 0.12).clamp(0.0, 1.0);
    final a = rise * (t < 0.6 ? 1.0 : (1 - (t - 0.6) / 0.4).clamp(0.0, 1.0));
    final rect = Offset.zero & size;
    final center = Offset(size.width / 2, size.height * 0.44);
    final paint = Paint()
      ..shader = RadialGradient(
        center: Alignment(0, (center.dy / size.height) * 2 - 1),
        radius: 0.9,
        colors: vignette
            ? [color.withValues(alpha: 0.25 * a), color.withValues(alpha: 0.7 * a)]
            : [color.withValues(alpha: 0.38 * a), color.withValues(alpha: 0.0)],
      ).createShader(rect);
    canvas.drawRect(rect, paint);
  }

  @override
  bool shouldRepaint(_BackdropPainter old) => old.t != t;
}

// ─────────────────────────── FOUR: confetti cannons ───────────────────────────

class _Paper {
  _Paper({
    required this.left,
    required this.angle,
    required this.speed,
    required this.delay,
    required this.size,
    required this.spin,
    required this.flip,
    required this.colorIndex,
    required this.round,
  });
  final bool left, round;
  final double angle, speed, delay, size, spin, flip;
  final int colorIndex;
}

class _CannonPainter extends CustomPainter {
  _CannonPainter(this.papers, this.t, this.colors);
  final List<_Paper> papers;
  final double t;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height, w = size.width;
    final paint = Paint();
    for (final pp in papers) {
      final k = ((t - pp.delay) / (0.85 - pp.delay)).clamp(0.0, 1.0);
      if (k <= 0) continue;
      // Projectile with air drag: fast launch, slows, then drifts down.
      final v = pp.speed * h * 0.62;
      final travel = 1 - math.exp(-k * 3.2);
      final x0 = pp.left ? 0.0 : w;
      final dir = pp.left ? 1.0 : -1.0;
      final x = x0 + dir * math.cos(pp.angle) * v * 0.55 * travel;
      final y = h + 10 - math.sin(pp.angle) * v * travel + k * k * h * 0.5;
      final alpha = k > 0.75 ? (1 - k) / 0.25 : 1.0;
      paint.color = colors[pp.colorIndex].withValues(alpha: alpha.clamp(0.0, 1.0));
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(pp.spin * k);
      if (pp.round) {
        canvas.drawCircle(Offset.zero, pp.size / 2.4, paint);
      } else {
        // Paper flutter: width breathes as it flips.
        final fw = pp.size * (0.25 + 0.75 * math.cos(pp.flip * k * math.pi).abs());
        canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: fw, height: pp.size * 0.5), paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_CannonPainter old) => old.t != t;
}

// ─────────────────────────── SIX: fireworks ───────────────────────────

class _Spark {
  _Spark({required this.angle, required this.speed, required this.colorIndex});
  final double angle, speed;
  final int colorIndex;
}

class _Burst {
  _Burst({required this.at, required this.start, required this.reach, required this.sparks});
  final Offset at;
  final double start, reach;
  final List<_Spark> sparks;
}

class _FireworksPainter extends CustomPainter {
  _FireworksPainter(this.bursts, this.t, this.colors);
  final List<_Burst> bursts;
  final double t;
  final List<Color> colors;

  Offset _pos(_Burst b, _Spark s, double k, Size size) {
    final r = b.reach * size.shortestSide * s.speed * Curves.easeOutCubic.transform(k);
    final c = Offset(b.at.dx * size.width, b.at.dy * size.height);
    return c + Offset(math.cos(s.angle) * r, math.sin(s.angle) * r + k * k * size.shortestSide * 0.12);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final dot = Paint();
    for (final b in bursts) {
      final k = ((t - b.start) / 0.6).clamp(0.0, 1.0);
      if (k <= 0 || k >= 1) continue;
      final alpha = k < 0.7 ? 1.0 : (1 - k) / 0.3;
      // Flash at the burst's heart.
      if (k < 0.15) {
        dot.color = Colors.white.withValues(alpha: (1 - k / 0.15) * 0.9);
        canvas.drawCircle(Offset(b.at.dx * size.width, b.at.dy * size.height), 18 * (1 - k / 0.15) + 4, dot);
      }
      for (final s in b.sparks) {
        final head = _pos(b, s, k, size);
        final tail = _pos(b, s, math.max(0, k - 0.09), size);
        final color = colors[s.colorIndex];
        line
          ..strokeWidth = 2.6 * (1 - k * 0.6)
          ..shader = LinearGradient(colors: [color.withValues(alpha: 0), color.withValues(alpha: alpha)])
              .createShader(Rect.fromPoints(tail, head));
        canvas.drawLine(tail, head, line);
        // Twinkle near the end.
        if (k > 0.55 && (s.angle * 1000).toInt().isEven) {
          dot.color = Colors.white.withValues(alpha: alpha * (0.5 + 0.5 * math.sin(k * 60 + s.angle * 7)).clamp(0.0, 1.0));
          canvas.drawCircle(head, 1.6, dot);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_FireworksPainter old) => old.t != t;
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.t, this.color);
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final k = (t / 0.55).clamp(0.0, 1.0);
    if (k >= 1) return;
    final e = Curves.easeOutCubic.transform(k);
    canvas.drawCircle(
      Offset(size.width / 2, size.height * 0.44),
      40 + e * size.longestSide * 0.6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12 * (1 - e) + 1
        ..color = color.withValues(alpha: 0.7 * (1 - e)),
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.t != t;
}

// ─────────────────────────── OUT: stumps broken ───────────────────────────

class _StumpsPainter extends CustomPainter {
  _StumpsPainter(this.t);
  final double t;

  static const _impact = 0.16;

  @override
  void paint(Canvas canvas, Size size) {
    // The wicket stands below the badge.
    final base = Offset(size.width / 2, size.height * 0.44 + 190);
    const stumpH = 120.0, stumpW = 9.0, gap = 22.0;
    final k = ((t - _impact) / 0.5).clamp(0.0, 1.0); // after impact
    final hit = t >= _impact;
    final e = Curves.easeOutBack.transform(k);

    final wood = Paint()..color = _wood;
    final edge = Paint()
      ..color = Colors.black.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    // Ground shadow.
    canvas.drawOval(
      Rect.fromCenter(center: base + const Offset(0, 4), width: 120, height: 14),
      Paint()..color = Colors.black.withValues(alpha: 0.25),
    );

    // Stumps: the middle one is knocked back furthest.
    final tilts = [-0.10, 0.42, 0.16];
    for (var i = 0; i < 3; i++) {
      final x = base.dx + (i - 1) * gap;
      canvas.save();
      canvas.translate(x, base.dy);
      canvas.rotate(hit ? tilts[i] * e : 0);
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(-stumpW / 2, -stumpH, stumpW, stumpH), const Radius.circular(3));
      canvas.drawRRect(r, wood);
      canvas.drawRRect(r, edge);
      canvas.restore();
    }

    // Bails: on top until impact, then fly up and away, spinning.
    for (var i = 0; i < 2; i++) {
      final rest = Offset(base.dx + (i == 0 ? -gap / 2 : gap / 2), base.dy - stumpH - 3);
      Offset at = rest;
      double rot = 0;
      if (hit) {
        final dir = i == 0 ? -1.0 : 1.0;
        final kk = ((t - _impact) / 0.7).clamp(0.0, 1.0);
        at = rest + Offset(dir * 150 * kk, -230 * kk + 520 * kk * kk);
        rot = dir * kk * 9;
      }
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(rot);
      final bail = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: gap - 2, height: 6), const Radius.circular(3));
      canvas.drawRRect(bail, wood);
      canvas.drawRRect(bail, edge);
      canvas.restore();
    }

    // The ball: streaks in from the left, then rebounds and drops.
    const ballR = 11.0;
    Offset ball;
    if (!hit) {
      final kk = Curves.easeIn.transform(t / _impact);
      ball = Offset(-20 + (base.dx - 20) * kk, base.dy - 55 + (1 - kk) * -40);
      // Motion streak.
      canvas.drawLine(
        ball - const Offset(46, -14),
        ball,
        Paint()
          ..strokeWidth = ballR * 1.4
          ..strokeCap = StrokeCap.round
          ..shader = LinearGradient(colors: [_leather.withValues(alpha: 0), _leather.withValues(alpha: 0.5)])
              .createShader(Rect.fromPoints(ball - const Offset(46, -14), ball)),
      );
    } else {
      final kk = ((t - _impact) / 0.5).clamp(0.0, 1.0);
      ball = Offset(base.dx - 20 - 70 * kk, base.dy - 55 + 60 * kk * kk - 30 * kk);
    }
    // Light rim so the leather reads on dark and light backgrounds.
    canvas.drawCircle(ball, ballR + 2, Paint()..color = Colors.white.withValues(alpha: 0.85));
    canvas.drawCircle(ball, ballR, Paint()..color = _leather);
    canvas.drawArc(
      Rect.fromCircle(center: ball, radius: ballR - 3),
      -0.6,
      2.2,
      false,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // Impact flash + dust.
    if (hit && k < 0.35) {
      final f = 1 - k / 0.35;
      canvas.drawCircle(
        Offset(base.dx, base.dy - 55),
        26 + 40 * (1 - f),
        Paint()..color = Colors.white.withValues(alpha: 0.55 * f),
      );
    }
  }

  @override
  bool shouldRepaint(_StumpsPainter old) => old.t != t;
}
