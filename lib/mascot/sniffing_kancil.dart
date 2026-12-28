// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import 'kancil_mascot.dart';

/// Kancil sniffing around for something that isn't there: nose to the
/// ground, it walks one way, looks up puzzled, turns and tries the other
/// way, over and over. Shown when a search finds nothing.
///
/// With reduced motion, Kancil stands still with its nose to the ground.
class SniffingKancil extends StatefulWidget {
  const SniffingKancil({super.key, this.width = 260});

  /// The width of the ground Kancil walks on. The height follows.
  final double width;

  /// How long one walk there and back takes.
  static const loop = Duration(milliseconds: 8400);

  @override
  State<SniffingKancil> createState() => _SniffingKancilState();
}

class _SniffingKancilState extends State<SniffingKancil>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: SniffingKancil.loop,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _clock.stop();
      _clock.value = 0;
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final theme = Theme.of(context);
    final ink = theme.colorScheme.onSurfaceVariant;
    final mark = theme.textTheme.headlineSmall ?? const TextStyle();
    return Semantics(
      label: 'Kancil, an origami mouse-deer, sniffing around',
      image: true,
      child: AnimatedBuilder(
        animation: _clock,
        builder: (context, _) => CustomPaint(
          size: Size(widget.width, widget.width * _heightRatio),
          painter: _SniffPainter(
            sniffAt(_clock.value * _length, still: still),
            ink: ink,
            mark: mark,
          ),
        ),
      ),
    );
  }
}

/// The drawing's height for its width.
const _heightRatio = 0.42;

/// Pixels per drawing unit, for a drawing [_baseWidth] wide.
const _baseScale = 0.6;
const _baseWidth = 260.0;

/// Where Kancil's middle is in its own drawing (see [KancilStance]).
const _centre = 105.0;

/// One loop, in seconds.
final _length = SniffingKancil.loop.inMilliseconds / 1000;

/// Each half of the loop: a walk, a look up, a turn and the head going
/// back down. Times in seconds from the start of the half.
const _walkEnd = 2.4;
const _headUpEnd = 2.75;
const _lookEnd = 3.45;
const _turnEnd = 3.9;

/// How far Kancil's head is down while it sniffs along.
const _sniffing = 0.82;

/// Where Kancil walks, as fractions of the width (its middle).
const _from = 0.3, _to = 0.7;

/// Where everything is at one moment of the loop.
@immutable
class SniffFrame {
  const SniffFrame({
    required this.x,
    required this.facing,
    required this.headDown,
    required this.travel,
    required this.speed,
    required this.time,
    this.puzzled = 0,
  });

  /// Kancil's middle, as a fraction of the width.
  final double x;

  /// 1 facing right, -1 facing left; in between while turning.
  final double facing;

  /// 0 looking ahead, 1 nose to the ground.
  final double headDown;

  /// How far Kancil has walked this half, in drawing units.
  final double travel;

  /// How fast it walks, from 0 (still) to 1.
  final double speed;

  /// Seconds into the loop, for the sniffing nose and the puffs.
  final double time;

  /// How much the puzzled question mark shows, from 0 to 1.
  final double puzzled;
}

/// Kancil at [time] seconds into the loop; with [still], the frame shown
/// for reduced motion.
SniffFrame sniffAt(double time, {bool still = false}) {
  if (still) {
    return const SniffFrame(
      x: 0.5,
      facing: 1,
      headDown: _sniffing,
      travel: 0,
      speed: 0,
      time: 0,
    );
  }
  final half = _length / 2;
  final second = time >= half;
  final t = second ? time - half : time;
  final dir = second ? -1.0 : 1.0;
  final start = second ? _to : _from, end = second ? _from : _to;

  final walk = (t / _walkEnd).clamp(0.0, 1.0);
  final eased = Curves.easeInOut.transform(walk);
  final x = lerpDouble(start, end, eased)!;
  // easeInOut is fastest in the middle, at twice the average pace.
  final pace = walk < 1 ? _easeSlope(walk) / 2 : 0.0;

  var headDown = _sniffing;
  if (t > _walkEnd && t <= _headUpEnd) {
    headDown =
        _sniffing * (1 - _ease((t - _walkEnd) / (_headUpEnd - _walkEnd)));
  } else if (t > _headUpEnd && t <= _turnEnd) {
    headDown = 0;
  } else if (t > _turnEnd) {
    headDown = _sniffing * _ease((t - _turnEnd) / (half - _turnEnd));
  }

  var facing = dir;
  if (t > _lookEnd && t <= _turnEnd) {
    facing =
        dir * math.cos(math.pi * _ease((t - _lookEnd) / (_turnEnd - _lookEnd)));
  } else if (t > _turnEnd) {
    facing = -dir;
  }

  // The question mark pops up while Kancil looks around, and fades.
  var puzzled = 0.0;
  if (t > _headUpEnd - 0.1 && t < _turnEnd) {
    final u = (t - (_headUpEnd - 0.1)) / (_turnEnd - _headUpEnd + 0.1);
    puzzled = math.sin(math.pi * u.clamp(0.0, 1.0));
  }

  return SniffFrame(
    x: x,
    facing: facing,
    headDown: headDown,
    travel: (x - start).abs() * _baseWidth / _baseScale,
    speed: (pace * 0.9).clamp(0.0, 1.0),
    time: time,
    puzzled: puzzled,
  );
}

double _ease(double t) => Curves.easeInOut.transform(t.clamp(0.0, 1.0));

/// The slope of [Curves.easeInOut] at [t], close enough for a walk.
double _easeSlope(double t) {
  const dt = 0.01;
  final a = Curves.easeInOut.transform(math.max(0, t - dt));
  final b = Curves.easeInOut.transform(math.min(1, t + dt));
  return (b - a) / (math.min(1, t + dt) - math.max(0, t - dt));
}

/// Kancil's stance in [f], with its nose twitching as it sniffs.
KancilStance sniffStance(SniffFrame f) {
  final stance = kancilTrotting(f.travel, speed: f.speed, headDown: f.headDown);
  if (f.headDown < 0.3) {
    // Looking about, head tipped up a little.
    final look = 1 - f.headDown / 0.3;
    return KancilStance.lerp(stance, _lookingUp, look);
  }
  final twitch = math.sin(f.time * 2 * math.pi * 5) * 3 * f.headDown;
  return _withHeadTilt(stance, stance.headTilt + twitch);
}

KancilStance _withHeadTilt(KancilStance s, double headTilt) => KancilStance(
  lift: s.lift,
  shift: s.shift,
  tilt: s.tilt,
  headTilt: headTilt,
  eyeOpen: s.eyeOpen,
  nearBack: s.nearBack,
  farBack: s.farBack,
  nearFront: s.nearFront,
  farFront: s.farFront,
  backBend: s.backBend,
  frontBend: s.frontBend,
  haunch: s.haunch,
);

/// Head up and tipped back, wondering where it went.
const _lookingUp = KancilStance(
  headTilt: -12,
  tilt: -2,
  nearBack: Offset(66, 150),
  farBack: Offset(78, 150),
  nearFront: Offset(130, 150),
  farFront: Offset(141, 150),
);

class _SniffPainter extends CustomPainter {
  _SniffPainter(this.frame, {required this.ink, required this.mark});

  final SniffFrame frame;
  final Color ink;

  /// The question mark's text style.
  final TextStyle mark;

  @override
  void paint(Canvas canvas, Size size) {
    final f = frame;
    final scale = _baseScale * size.width / _baseWidth;
    final floor = size.height - 6 * scale / _baseScale;
    final x = f.x * size.width;
    final stance = sniffStance(f);

    // The shadow, narrower mid-turn.
    canvas.save();
    canvas.translate(x, floor);
    canvas.scale(scale * f.facing.abs().clamp(0.4, 1), scale);
    canvas.translate(-_centre, -KancilStance.ground);
    paintKancilShadow(canvas, spread: 0.9);
    canvas.restore();

    // Kancil, mirrored when facing left.
    canvas.save();
    canvas.translate(x, floor);
    canvas.scale(scale * f.facing, scale);
    canvas.translate(-_centre, -KancilStance.ground);
    paintKancil(canvas, stance);
    final nose = kancilMouth(stance);
    canvas.restore();

    Offset toCanvas(Offset p) => Offset(
      x + (p.dx - _centre) * scale * f.facing,
      floor + (p.dy - KancilStance.ground) * scale,
    );

    // Little puffs from the nose while it sniffs along: each one starts at
    // the nose and drifts up and back as it fades.
    if (f.headDown > 0.5 && f.speed > 0) {
      const every = 0.45, life = 0.9;
      final at = toCanvas(nose + const Offset(4, -2));
      for (var k = 0; k < 2; k++) {
        final age = f.time % every + k * every;
        final u = age / life;
        if (u >= 1) continue;
        final fade = (1 - u) * (f.headDown - 0.5) / (_sniffing - 0.5);
        final drift = Offset(-f.facing * 10 * u, -14 * u) * scale / _baseScale;
        canvas.drawCircle(
          at + drift,
          (1.6 + 2.4 * u) * scale / _baseScale,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = ink.withValues(alpha: 0.5 * fade.clamp(0.0, 1.0)),
        );
      }
    }

    // A question mark over its head while it looks around.
    if (f.puzzled > 0.01) {
      final top = toCanvas(const Offset(150, 4));
      final text = TextPainter(
        text: TextSpan(
          text: '?',
          style: mark.copyWith(
            fontSize: 26 * scale / _baseScale,
            fontWeight: FontWeight.w700,
            color: ink.withValues(alpha: f.puzzled.clamp(0.0, 1.0)),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final rise = 6 * (1 - f.puzzled) * scale / _baseScale;
      text.paint(
        canvas,
        Offset(top.dx - text.width / 2, top.dy - text.height + rise),
      );
      text.dispose();
    }
  }

  @override
  bool shouldRepaint(_SniffPainter oldDelegate) =>
      oldDelegate.frame != frame ||
      oldDelegate.ink != ink ||
      oldDelegate.mark != mark;
}
