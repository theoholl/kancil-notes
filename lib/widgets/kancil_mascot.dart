// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

/// How Kancil is posed in a still [KancilMascot].
enum KancilPose {
  /// Standing, looking ahead.
  standing,

  /// Lying down with its legs folded and eyes closed, waiting.
  resting,
}

/// Kancil the mouse-deer, folded from paper.
///
/// Drawn in code from flat facets, so it stays sharp at any size and needs
/// no image asset. The mouse-deer faces right. Its legs have joints, so any
/// [KancilStance] can be drawn, and two stances can be blended; see
/// [paintKancil].
class KancilMascot extends StatelessWidget {
  const KancilMascot({
    super.key,
    this.width = 120,
    this.pose = KancilPose.standing,
    this.shadow = true,
  });

  /// The drawing's width. Its height follows from the pose's proportions.
  final double width;

  final KancilPose pose;

  /// Whether to draw a soft shadow underneath.
  final bool shadow;

  /// The part of the drawing's coordinate space each pose fills.
  static Rect viewBoxOf(KancilPose pose) => switch (pose) {
    KancilPose.standing => const Rect.fromLTWH(28, 4, 174, 156),
    KancilPose.resting => const Rect.fromLTWH(30, 36, 172, 126),
  };

  /// The stance each pose is drawn in.
  static KancilStance stanceOf(KancilPose pose) => switch (pose) {
    KancilPose.standing => KancilStance.standing,
    KancilPose.resting => KancilStance.resting,
  };

  @override
  Widget build(BuildContext context) {
    final box = viewBoxOf(pose);
    return Semantics(
      label: pose == KancilPose.resting
          ? 'Kancil, an origami mouse-deer, resting'
          : 'Kancil, an origami mouse-deer',
      image: true,
      child: CustomPaint(
        size: Size(width, width * box.height / box.width),
        painter: _KancilPainter(pose: pose, shadow: shadow),
      ),
    );
  }
}

/// Where Kancil's body, head and feet are. Coordinates are those of the
/// drawing: the ground is at y = [KancilStance.ground], and the standing
/// mouse-deer is about 170 wide.
@immutable
class KancilStance {
  const KancilStance({
    this.lift = 0,
    this.shift = 0,
    this.tilt = 0,
    this.headTilt = 0,
    this.eyeOpen = 1,
    required this.nearBack,
    required this.farBack,
    required this.nearFront,
    required this.farFront,
    this.backBend = -1,
    this.frontBend = 1,
  });

  /// The height of the ground, where hooves rest.
  static const ground = 154.0;

  /// How far the body sits below its standing height (negative is higher).
  final double lift;

  /// How far the body sits forward of its standing place.
  final double shift;

  /// The body's rotation in degrees; positive tips the nose down.
  final double tilt;

  /// The head and neck's rotation relative to the body, in degrees;
  /// positive tips the nose down.
  final double headTilt;

  /// 0 for closed eyes, 1 for open.
  final double eyeOpen;

  /// Where each ankle (the top of the hoof) is.
  final Offset nearBack, farBack, nearFront, farFront;

  /// Which way the hind and front legs fold: -1 bends the joint backwards,
  /// 1 forwards. Values in between straighten and shorten the leg, which
  /// lets one stance blend into another.
  final double backBend, frontBend;

  static const standing = KancilStance(
    nearBack: Offset(66, 150),
    farBack: Offset(78, 150),
    nearFront: Offset(130, 150),
    farFront: Offset(141, 150),
  );

  /// Lying down, legs folded under, eyes closed.
  static const resting = KancilStance(
    lift: 30,
    headTilt: -6,
    eyeOpen: 0,
    nearBack: Offset(58, 150),
    farBack: Offset(72, 150),
    nearFront: Offset(120, 150),
    farFront: Offset(130, 150),
    backBend: 1,
    frontBend: 1,
  );

  /// Gathering for a jump: low, hindquarters down, looking up.
  static const crouch = KancilStance(
    lift: 12,
    tilt: -5,
    headTilt: -10,
    nearBack: Offset(66, 150),
    farBack: Offset(78, 150),
    nearFront: Offset(130, 150),
    farFront: Offset(141, 150),
  );

  /// Pushing off: stretched out and nose up, hind legs straight, front
  /// legs folding.
  static const pushOff = KancilStance(
    lift: -16,
    shift: 6,
    tilt: -24,
    headTilt: -8,
    nearBack: Offset(48, 152),
    farBack: Offset(58, 152),
    nearFront: Offset(150, 112),
    farFront: Offset(158, 106),
  );

  /// In the air: front legs tucked, hind legs trailing.
  static const flying = KancilStance(
    lift: -8,
    tilt: -6,
    headTilt: -4,
    nearBack: Offset(30, 126),
    farBack: Offset(40, 124),
    nearFront: Offset(146, 104),
    farFront: Offset(154, 100),
  );

  /// About to land: nose down, front legs reaching for the ground, hind
  /// legs tucked.
  static const reach = KancilStance(
    lift: -6,
    tilt: 12,
    headTilt: 4,
    nearBack: Offset(76, 136),
    farBack: Offset(88, 134),
    nearFront: Offset(156, 150),
    farFront: Offset(166, 146),
  );

  /// Just landed: low, taking the weight.
  static const land = KancilStance(
    lift: 12,
    tilt: 4,
    headTilt: 4,
    nearBack: Offset(70, 150),
    farBack: Offset(82, 150),
    nearFront: Offset(132, 150),
    farFront: Offset(143, 150),
  );

  static KancilStance lerp(KancilStance a, KancilStance b, double t) =>
      KancilStance(
        lift: lerpDouble(a.lift, b.lift, t)!,
        shift: lerpDouble(a.shift, b.shift, t)!,
        tilt: lerpDouble(a.tilt, b.tilt, t)!,
        headTilt: lerpDouble(a.headTilt, b.headTilt, t)!,
        eyeOpen: lerpDouble(a.eyeOpen, b.eyeOpen, t)!,
        nearBack: Offset.lerp(a.nearBack, b.nearBack, t)!,
        farBack: Offset.lerp(a.farBack, b.farBack, t)!,
        nearFront: Offset.lerp(a.nearFront, b.nearFront, t)!,
        farFront: Offset.lerp(a.farFront, b.farFront, t)!,
        backBend: lerpDouble(a.backBend, b.backBend, t)!,
        frontBend: lerpDouble(a.frontBend, b.frontBend, t)!,
      );
}

/// Paints Kancil in [stance], in the drawing's own coordinates (see
/// [KancilStance]), without a shadow.
void paintKancil(Canvas canvas, KancilStance stance) {
  final fill = Paint()..style = PaintingStyle.fill;
  // A hairline in the same colour hides seams between neighbouring facets.
  final seam = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.6
    ..strokeJoin = StrokeJoin.round;
  void facet(Color color, List<Offset> points) {
    final path = Path()..addPolygon(points, true);
    canvas.drawPath(path, fill..color = color);
    canvas.drawPath(path, seam..color = color);
  }

  // The body turns about its middle, then moves.
  final body = Matrix4.identity()
    ..translateByDouble(stance.shift, stance.lift, 0, 1)
    ..translateByDouble(_bodyPivot.dx, _bodyPivot.dy, 0, 1)
    ..rotateZ(stance.tilt * math.pi / 180)
    ..translateByDouble(-_bodyPivot.dx, -_bodyPivot.dy, 0, 1);
  // The neck and head turn about the shoulder, on top of that.
  final head = body.clone()
    ..translateByDouble(_shoulder.dx, _shoulder.dy, 0, 1)
    ..rotateZ(stance.headTilt * math.pi / 180)
    ..translateByDouble(-_shoulder.dx, -_shoulder.dy, 0, 1);
  Offset at(Matrix4 m, Offset p) => MatrixUtils.transformPoint(m, p);

  final legs = [
    (_farBack, stance.farBack, stance.backBend),
    (_farFront, stance.farFront, stance.frontBend),
    (_nearBack, stance.nearBack, stance.backBend),
    (_nearFront, stance.nearFront, stance.frontBend),
  ];
  final hooves = <List<Offset>>[];
  void leg(int i) {
    final (spec, ankle, bend) = legs[i];
    final shape = spec.shape(at(body, spec.hip), ankle, bend);
    facet(spec.color, shape.leg);
    hooves.add(shape.hoof);
  }

  leg(0);
  leg(1);
  for (final f in _tail) {
    facet(f.color, [for (final p in f.points) at(body, p)]);
  }
  for (final f in _body) {
    facet(f.color, [for (final p in f.points) at(body, p)]);
  }
  leg(2);
  leg(3);
  for (final h in hooves) {
    facet(_ink, h);
  }
  for (final f in [..._neck, ..._head]) {
    facet(f.color, [for (final p in f.points) at(head, p)]);
  }

  // The eye: a curved line when closed, opening into a round eye.
  final eye = at(head, _eye);
  final open = stance.eyeOpen.clamp(0.0, 1.0);
  if (open < 0.35) {
    canvas.drawPath(
      Path()
        ..moveTo(eye.dx - 4, eye.dy)
        ..quadraticBezierTo(eye.dx, eye.dy + 3.4, eye.dx + 4, eye.dy - 0.4),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..color = _ink,
    );
  } else {
    final h = 7.2 * (open - 0.35) / 0.65;
    canvas.drawOval(
      Rect.fromCenter(center: eye, width: 7.2, height: math.max(1.6, h)),
      Paint()..color = _ink,
    );
    if (open > 0.8) {
      canvas.drawCircle(
        eye + const Offset(1.2, -1.2),
        1.1,
        Paint()..color = const Color(0xFFFFFFFF),
      );
    }
  }
}

/// Paints a soft shadow on the ground, centred under Kancil.
void paintKancilShadow(
  Canvas canvas, {
  double strength = 1,
  double spread = 1,
}) {
  if (strength <= 0) return;
  canvas.drawOval(
    Rect.fromCenter(
      center: const Offset(105, 155),
      width: 124 * spread,
      height: 8 * spread,
    ),
    Paint()..color = const Color(0xFF000000).withValues(alpha: 0.12 * strength),
  );
}

class _KancilPainter extends CustomPainter {
  const _KancilPainter({required this.pose, required this.shadow});

  final KancilPose pose;
  final bool shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final box = KancilMascot.viewBoxOf(pose);
    canvas.save();
    canvas.scale(size.width / box.width);
    canvas.translate(-box.left, -box.top);
    if (shadow) {
      paintKancilShadow(
        canvas,
        spread: pose == KancilPose.resting ? 130 / 124 : 1,
      );
    }
    paintKancil(canvas, KancilMascot.stanceOf(pose));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_KancilPainter oldDelegate) =>
      oldDelegate.pose != pose || oldDelegate.shadow != shadow;
}

// A paper palette: one tone per fold angle.
const _light = Color(0xFFD59A66);
const _mid = Color(0xFFB47A4A);
const _dark = Color(0xFF8A5733);
const _shade = Color(0xFF683F24);
const _cream = Color(0xFFF4E4CB);
const _creamShade = Color(0xFFE2CBA8);
const _ink = Color(0xFF3A2416);

const _bodyPivot = Offset(100, 90);
const _shoulder = Offset(138, 68);
const _eye = Offset(170, 44);

class _Facet {
  const _Facet(this.color, this.points);

  final Color color;
  final List<Offset> points;
}

/// A leg with two segments, from the hip to the ankle, and a hoof.
class _Leg {
  const _Leg({
    required this.hip,
    required this.upper,
    required this.lower,
    required this.widths,
    required this.color,
  });

  /// Where the leg meets the body, in the body's own coordinates.
  final Offset hip;
  final double upper, lower;

  /// The leg's width at the hip, the joint and the ankle.
  final (double, double, double) widths;
  final Color color;

  /// Folds the leg so that it reaches from [hip] to [ankle] (two-bone
  /// inverse kinematics), with the joint on the side [bend] picks.
  ({List<Offset> leg, List<Offset> hoof}) shape(
    Offset hip,
    Offset ankle,
    double bend,
  ) {
    var reach = ankle - hip;
    var distance = reach.distance;
    final longest = upper + lower - 0.01;
    if (distance > longest) {
      reach = reach / distance * longest;
      ankle = hip + reach;
      distance = longest;
    }
    final along = reach / math.max(distance, 0.001);
    // Sideways from the leg's line; for a leg pointing down, +x (forwards).
    final side = Offset(along.dy, -along.dx);
    // How far the joint sits along the line, and out to the side.
    final a =
        (upper * upper - lower * lower + distance * distance) /
        (2 * math.max(distance, 0.001));
    final out = math.sqrt(math.max(0, upper * upper - a * a));
    final joint = hip + along * a + side * (out * bend);

    final (hw, jw, aw) = widths;
    Offset normal(Offset from, Offset to) {
      final d = to - from;
      final l = math.max(d.distance, 0.001);
      return Offset(d.dy, -d.dx) / l;
    }

    final n1 = normal(hip, joint);
    final n2 = normal(joint, ankle);
    final nj = (n1 + n2) / math.max((n1 + n2).distance, 0.001);
    final shin = (ankle - joint) / math.max((ankle - joint).distance, 0.001);
    return (
      leg: [
        hip + n1 * (hw / 2),
        joint + nj * (jw / 2),
        ankle + n2 * (aw / 2),
        ankle - n2 * (aw / 2),
        joint - nj * (jw / 2),
        hip - n1 * (hw / 2),
      ],
      hoof: [
        ankle + n2 * (aw / 2),
        ankle - n2 * (aw / 2),
        ankle + shin * 4 - n2 * (aw / 2 + 1),
        ankle + shin * 4 + n2 * (aw / 2 + 1),
      ],
    );
  }
}

const _nearBack = _Leg(
  hip: Offset(61, 103),
  upper: 23,
  lower: 26,
  widths: (13, 6, 4),
  color: _dark,
);
const _farBack = _Leg(
  hip: Offset(74, 106),
  upper: 23,
  lower: 26,
  widths: (9, 5, 4),
  color: _shade,
);
const _nearFront = _Leg(
  hip: Offset(132, 106),
  upper: 21,
  lower: 25,
  widths: (10, 5, 4),
  color: _mid,
);
const _farFront = _Leg(
  hip: Offset(142.5, 103),
  upper: 21,
  lower: 26,
  widths: (7, 4.5, 4),
  color: _shade,
);

const _tail = [
  _Facet(_dark, [Offset(47, 82), Offset(56, 74), Offset(38, 70)]),
];

const _body = [
  _Facet(_light, [Offset(55, 72), Offset(100, 64), Offset(98, 113)]),
  _Facet(_mid, [Offset(55, 72), Offset(98, 113), Offset(66, 110)]),
  _Facet(_dark, [Offset(55, 72), Offset(66, 110), Offset(44, 90)]),
  _Facet(_mid, [Offset(100, 64), Offset(138, 68), Offset(136, 110)]),
  _Facet(_light, [Offset(100, 64), Offset(136, 110), Offset(98, 113)]),
  _Facet(_dark, [Offset(138, 68), Offset(152, 96), Offset(136, 110)]),
];

const _neck = [
  _Facet(_mid, [Offset(138, 68), Offset(144, 42), Offset(162, 62)]),
  _Facet(_dark, [Offset(138, 68), Offset(162, 62), Offset(152, 96)]),
  _Facet(_cream, [Offset(162, 62), Offset(152, 96), Offset(154, 78)]),
];

// Head, ears and nose.
const _head = [
  _Facet(_light, [Offset(144, 42), Offset(158, 26), Offset(162, 62)]),
  _Facet(_mid, [Offset(158, 26), Offset(196, 56), Offset(162, 62)]),
  _Facet(_creamShade, [Offset(162, 62), Offset(196, 56), Offset(170, 72)]),
  _Facet(_shade, [Offset(153, 33), Offset(143, 41), Offset(130, 20)]),
  _Facet(_dark, [Offset(160, 29), Offset(147, 37), Offset(148, 10)]),
  _Facet(_light, [Offset(160, 29), Offset(153, 33), Offset(148, 10)]),
  _Facet(_ink, [Offset(191, 53), Offset(197, 56), Offset(191, 59)]),
];
