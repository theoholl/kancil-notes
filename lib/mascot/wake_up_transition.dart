// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import 'kancil_mascot.dart';

/// Plays once, when the first note arrives on an empty list: the resting
/// Kancil wakes up, crouches, jumps up into the greeting card and lands,
/// while the list slides in.
///
/// [emptyState] and [list] build the two screens, each with its
/// [KancilMascot] under [fromKey] (resting) and [toKey] (standing), hidden
/// but kept in the layout when asked to. [list] should look exactly like
/// the list that replaces this widget in [onDone], so the hand-over doesn't
/// show.
class WakeUpTransition extends StatefulWidget {
  const WakeUpTransition({
    super.key,
    required this.emptyState,
    required this.list,
    required this.fromKey,
    required this.toKey,
    required this.onDone,
  });

  final Widget Function({required bool hideMascot}) emptyState;
  final Widget Function({required bool hideMascot}) list;
  final GlobalKey fromKey;
  final GlobalKey toKey;
  final VoidCallback onDone;

  static const duration = Duration(milliseconds: 1500);

  /// How far the list rises as it fades in.
  static const _rise = 24.0;

  @override
  State<WakeUpTransition> createState() => _WakeUpTransitionState();
}

class _WakeUpTransitionState extends State<WakeUpTransition>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: WakeUpTransition.duration,
  );

  /// The empty screen fades out as Kancil wakes up (0–0.3 s), and the list
  /// fades in and rises as Kancil lands (0.9–1.5 s).
  late final _emptyOut = CurvedAnimation(
    parent: _controller,
    curve: _interval(0, 0.3, Curves.easeIn),
  );
  late final _emptyOpacity = ReverseAnimation(_emptyOut);
  late final _listIn = CurvedAnimation(
    parent: _controller,
    curve: _interval(0.9, 1.5, Curves.easeOut),
  );

  _Jump? _jump;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final from = _rectOf(widget.fromKey);
      // The list starts [_rise] lower than where it ends up.
      final to = _rectOf(widget.toKey)?.translate(0, -WakeUpTransition._rise);
      if (from == null || to == null) {
        widget.onDone();
        return;
      }
      setState(() => _jump = _Jump(from, to));
      unawaited(
        _controller.forward().whenComplete(() {
          if (mounted) widget.onDone();
        }),
      );
    });
  }

  /// Where the widget under [key] sits, relative to this widget.
  Rect? _rectOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    final self = context.findRenderObject() as RenderBox?;
    if (box == null || self == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero, ancestor: self) & box.size;
  }

  @override
  void dispose() {
    _listIn.dispose();
    _emptyOut.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Nothing can be tapped until it's over: the list fades in over the
    // empty screen, so a tap would land on what can't be seen yet.
    // The two screens are built once; only their opacity, the list's
    // offset and the jump are redone each frame.
    return IgnorePointer(
      child: Stack(
        children: [
          Positioned.fill(
            child: FadeTransition(
              opacity: _emptyOpacity,
              // Until the jump is measured, the resting Kancil stays as it was.
              child: widget.emptyState(hideMascot: _jump != null),
            ),
          ),
          Positioned.fill(
            child: FadeTransition(
              opacity: _listIn,
              child: AnimatedBuilder(
                animation: _listIn,
                builder: (context, child) => Transform.translate(
                  offset: Offset(
                    0,
                    WakeUpTransition._rise * (1 - _listIn.value),
                  ),
                  child: child,
                ),
                child: widget.list(hideMascot: true),
              ),
            ),
          ),
          if (_jump != null)
            Positioned.fill(
              child: CustomPaint(painter: _JumpPainter(_jump!, _controller)),
            ),
        ],
      ),
    );
  }
}

/// The span from [begin] to [end] seconds of the [_Jump], as an [Interval]
/// of the whole.
Interval _interval(double begin, double end, Curve curve) =>
    Interval(begin / _Jump.length, end / _Jump.length, curve: curve);

/// How far [time] is through the span from [begin] to [end], from 0 to 1.
double _span(double time, double begin, double end, [Curve? curve]) {
  final t = ((time - begin) / (end - begin)).clamp(0.0, 1.0);
  return curve == null ? t : curve.transform(t);
}

/// The jump from the resting Kancil's place to the greeting card's.
///
/// Times are in seconds: wake up (0–0.35), crouch (–0.55), push off
/// (–0.65), fly (–1.1), land (–1.25) and settle (–1.5).
class _Jump {
  _Jump(Rect from, Rect to)
    : fromScale = from.width / _restBox.width,
      toScale = to.width / _standBox.width,
      fromGround = _groundOf(from, _restBox),
      toGround = _groundOf(to, _standBox) {
    // A thrown ball's path: sideways at a steady speed, up and down under
    // gravity, peaking a little above where it lands. If that would lift
    // the ear tips out of view at the top, peak lower.
    var apex = _apex;
    for (var i = 0; i < 4; i++) {
      _aim(apex);
      final overshoot = _margin - _highestPoint();
      if (overshoot <= 0) break;
      apex = math.max(0, apex - overshoot - 1);
    }
  }

  /// Sets the path so that it peaks [apex] above where it lands.
  void _aim(double apex) {
    final drop = toGround.dy - fromGround.dy;
    final peak = math.min(drop, 0.0) - apex;
    // y(t) = b·t + c·t², with y(1) = drop and the lowest point at peak.
    final root = math.sqrt(math.max(0, peak * (peak - drop)));
    var b = 2 * peak - 2 * root;
    if (drop - b == 0 || -b / (2 * (drop - b)) >= 1) b = 2 * peak + 2 * root;
    _b = b;
    _c = drop - b;
  }

  /// The highest point Kancil's ears reach in the air, in this widget's
  /// coordinates.
  double _highestPoint() {
    var top = double.infinity;
    for (var i = 0; i <= 40; i++) {
      final time = lerpDouble(_takeOff, _touchDown, i / 40)!;
      final y =
          groundAt(time).dy +
          (kancilTop(stanceAt(time)) - KancilStance.ground) * scaleAt(time);
      top = math.min(top, y);
    }
    return top;
  }

  /// How close to the top the ears may come.
  static const _margin = 4.0;

  static const length = 1.5;
  static const _takeOff = 0.65;
  static const _touchDown = 1.1;
  // Just enough to clear the card's edge; there's little room above it.
  static const _apex = 24.0;

  static final _restBox = KancilMascot.viewBoxOf(KancilPose.resting);
  static final _standBox = KancilMascot.viewBoxOf(KancilPose.standing);

  /// The point on the ground under Kancil's middle, in [mascot]'s place.
  static Offset _groundOf(Rect mascot, Rect viewBox) {
    final scale = mascot.width / viewBox.width;
    return mascot.topLeft +
        Offset(
          (KancilStance.centre - viewBox.left) * scale,
          (KancilStance.ground - viewBox.top) * scale,
        );
  }

  final double fromScale, toScale;
  final Offset fromGround, toGround;
  double _b = 0, _c = 0;

  /// How far through the flight [time] is, from 0 to 1.
  static double flight(double time) => _span(time, _takeOff, _touchDown);

  Offset groundAt(double time) {
    final t = flight(time);
    final x = lerpDouble(fromGround.dx, toGround.dx, t)!;
    final y = fromGround.dy + _b * t + _c * t * t;
    return Offset(x, y);
  }

  double scaleAt(double time) =>
      lerpDouble(fromScale, toScale, Curves.easeInOut.transform(flight(time)))!;

  KancilStance stanceAt(double time) {
    const s = KancilStance.lerp;
    if (time < 0.35) {
      return s(
        KancilStance.resting,
        KancilStance.standing,
        _span(time, 0, 0.35, Curves.easeInOut),
      );
    }
    if (time < 0.55) {
      return s(
        KancilStance.standing,
        KancilStance.crouch,
        _span(time, 0.35, 0.55, Curves.easeInOut),
      );
    }
    if (time < _takeOff) {
      return s(
        KancilStance.crouch,
        KancilStance.pushOff,
        _span(time, 0.55, _takeOff, Curves.easeOut),
      );
    }
    if (time < 0.85) {
      return s(
        KancilStance.pushOff,
        KancilStance.flying,
        _span(time, _takeOff, 0.85, Curves.easeOut),
      );
    }
    if (time < _touchDown) {
      return s(
        KancilStance.flying,
        KancilStance.reach,
        _span(time, 0.85, _touchDown, Curves.easeInOut),
      );
    }
    if (time < 1.25) {
      return s(
        KancilStance.reach,
        KancilStance.land,
        _span(time, _touchDown, 1.25, Curves.easeOut),
      );
    }
    return s(
      KancilStance.land,
      KancilStance.standing,
      _span(time, 1.25, length, Curves.easeInOutBack),
    );
  }
}

class _JumpPainter extends CustomPainter {
  _JumpPainter(this.jump, this.progress) : super(repaint: progress);

  final _Jump jump;

  /// How far through the jump it is, from 0 to 1.
  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    final time = progress.value * _Jump.length;
    final ground = jump.groundAt(time);
    final scale = jump.scaleAt(time);

    // Two shadows, one on each floor. Each shrinks and fades as Kancil
    // rises above it, and the landing one grows as Kancil comes down.
    final aboveStart = (jump.fromGround.dy - ground.dy) / jump.fromScale;
    final aboveEnd = (jump.toGround.dy - ground.dy) / jump.toScale;
    final flight = _Jump.flight(time);
    _shadow(
      canvas,
      Offset(ground.dx, jump.fromGround.dy),
      jump.fromScale,
      strength: flight >= 1 ? 0 : (1 - aboveStart / 70).clamp(0.0, 1.0),
      // Lying down, Kancil covers a little more ground.
      spread: lerpDouble(130 / 124, 1, _span(time, 0, 0.35))!,
    );
    if (flight > 0.4) {
      final near = flight >= 1
          ? 1.0
          : (1 - aboveEnd.abs() / 90).clamp(0.0, 1.0);
      _shadow(
        canvas,
        Offset(ground.dx, jump.toGround.dy),
        jump.toScale,
        strength: near,
        spread: 0.5 + 0.5 * near,
      );
    }

    canvas.save();
    placeKancil(canvas, ground, scale);
    paintKancil(canvas, jump.stanceAt(time));
    canvas.restore();
  }

  void _shadow(
    Canvas canvas,
    Offset ground,
    double scale, {
    required double strength,
    required double spread,
  }) {
    if (strength <= 0) return;
    canvas.save();
    placeKancil(canvas, ground, scale);
    paintKancilShadow(canvas, strength: strength, spread: spread);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_JumpPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.jump != jump;
}
