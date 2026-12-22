// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'kancil_mascot.dart';

/// Kancil leaping for joy on the spot: it crouches, jumps up with its legs
/// tucked, lands and stands. Plays once, when it is first shown.
class LeapingKancil extends StatefulWidget {
  const LeapingKancil({super.key, this.width = 96, this.onDone});

  /// The drawing's width. The widget is tall enough for the leap.
  final double width;

  /// Called once Kancil has landed and stands still.
  final VoidCallback? onDone;

  static const duration = Duration(milliseconds: 1400);

  /// How high the leap goes, in drawing units.
  static const height = 46.0;

  @override
  State<LeapingKancil> createState() => _LeapingKancilState();
}

class _LeapingKancilState extends State<LeapingKancil>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: LeapingKancil.duration,
  );

  @override
  void initState() {
    super.initState();
    unawaited(
      _controller.forward().whenComplete(() {
        if (mounted) widget.onDone?.call();
      }),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final box = _viewBox;
    return Semantics(
      label: 'Kancil, an origami mouse-deer, leaping for joy',
      image: true,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          size: Size(widget.width, widget.width * box.height / box.width),
          painter: _LeapPainter(
            _controller.value * LeapingKancil.duration.inMilliseconds / 1000,
          ),
        ),
      ),
    );
  }
}

/// The standing pose's box, with room above for the leap.
final _viewBox = () {
  final stand = KancilMascot.viewBoxOf(KancilPose.standing);
  return Rect.fromLTRB(
    stand.left,
    stand.top - LeapingKancil.height,
    stand.right,
    stand.bottom,
  );
}();

double _span(double time, double begin, double end, [Curve? curve]) {
  final t = ((time - begin) / (end - begin)).clamp(0.0, 1.0);
  return curve == null ? t : curve.transform(t);
}

/// Times are in seconds: crouch (0–0.3), push off (–0.4), fly (–0.85),
/// land (–1.0) and stand (–1.4).
const _takeOff = 0.4;
const _touchDown = 0.85;

/// Kancil's stance at [time].
KancilStance leapStanceAt(double time) {
  const s = KancilStance.lerp;
  if (time < 0.3) {
    return s(
      KancilStance.standing,
      KancilStance.crouch,
      _span(time, 0, 0.3, Curves.easeInOut),
    );
  }
  if (time < _takeOff) {
    return s(
      KancilStance.crouch,
      KancilStance.pushOff,
      _span(time, 0.3, _takeOff, Curves.easeOut),
    );
  }
  if (time < 0.6) {
    return s(
      KancilStance.pushOff,
      KancilStance.flying,
      _span(time, _takeOff, 0.6, Curves.easeOut),
    );
  }
  if (time < _touchDown) {
    return s(
      KancilStance.flying,
      KancilStance.reach,
      _span(time, 0.6, _touchDown, Curves.easeInOut),
    );
  }
  if (time < 1.0) {
    return s(
      KancilStance.reach,
      KancilStance.land,
      _span(time, _touchDown, 1.0, Curves.easeOut),
    );
  }
  return s(
    KancilStance.land,
    KancilStance.standing,
    _span(time, 1.0, 1.4, Curves.easeInOutBack),
  );
}

/// How far above the ground Kancil is at [time], in drawing units.
double leapHeightAt(double time) {
  final t = _span(time, _takeOff, _touchDown);
  return LeapingKancil.height * math.sin(math.pi * t);
}

class _LeapPainter extends CustomPainter {
  _LeapPainter(this.time);

  final double time;

  @override
  void paint(Canvas canvas, Size size) {
    final box = _viewBox;
    final up = leapHeightAt(time);
    canvas.save();
    canvas.scale(size.width / box.width);
    canvas.translate(-box.left, -box.top);
    // The shadow stays on the ground, fading as Kancil rises.
    paintKancilShadow(
      canvas,
      strength: 1 - 0.6 * up / LeapingKancil.height,
      spread: 1 - 0.3 * up / LeapingKancil.height,
    );
    canvas.translate(0, -up);
    paintKancil(canvas, leapStanceAt(time));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LeapPainter oldDelegate) => oldDelegate.time != time;
}
