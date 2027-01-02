// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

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
    KancilPose.resting => const Rect.fromLTWH(30, 40, 172, 122),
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
    this.haunch = 0,
  });

  /// The height of the ground, where hooves rest.
  static const ground = 154.0;

  /// Where Kancil's middle is across, the point it is placed by; see
  /// [placeKancil].
  static const centre = 105.0;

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

  /// How far the legs are folded flat under the body, from 0 (free) to 1
  /// (lying down: the hind legs a wide haunch, the front legs stretched
  /// forward along the ground).
  final double haunch;

  static const standing = KancilStance(
    nearBack: Offset(66, 150),
    farBack: Offset(78, 150),
    nearFront: Offset(130, 150),
    farFront: Offset(141, 150),
  );

  /// Lying down, eyes closed: the body rests just above the ground, the
  /// hind legs fold into a haunch and the front legs lie stretched forward.
  static const resting = KancilStance(
    lift: 34,
    headTilt: -6,
    eyeOpen: 0,
    // The hind legs are drawn folded (see _Leg.folded); these only matter
    // on the way to or from lying down.
    nearBack: Offset(70, 153),
    farBack: Offset(82, 153),
    nearFront: Offset(166, 153),
    farFront: Offset(160, 153),
    backBend: 1,
    frontBend: 1,
    haunch: 1,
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

  /// Reaching down to the ground, nose to it.
  static const headDown = KancilStance(
    lift: 14,
    tilt: 16,
    headTilt: 64,
    nearBack: Offset(64, 150),
    farBack: Offset(76, 150),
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
        haunch: lerpDouble(a.haunch, b.haunch, t)!,
      );
}

/// Kancil's stance mid-trot, [travel] drawing units along, moving at
/// [speed] (0 still, 1 full trot), with its head [headDown] (0 looking
/// ahead, 1 nose to the ground).
KancilStance kancilTrotting(
  double travel, {
  double speed = 1,
  double headDown = 0,
}) {
  const stride = 48.0; // drawing units per full step cycle
  const reach = stride / 4;
  final cycle = travel / stride;
  Offset foot(Offset base, double phase, double height) {
    final u = (cycle + phase) % 1;
    double dx, dy;
    if (u < 0.5) {
      // On the ground, sliding back as the body moves on.
      dx = reach * (1 - 4 * u);
      dy = 0;
    } else {
      // In the air, swinging forward.
      final s = (u - 0.5) * 2;
      dx = -reach + 2 * reach * Curves.easeInOut.transform(s);
      dy = -math.sin(math.pi * s) * height;
    }
    return base + Offset(dx, dy) * speed;
  }

  const st = KancilStance.standing;
  final bob = math.cos(4 * math.pi * cycle) * 1.5 * speed;
  final trot = KancilStance(
    lift: bob,
    tilt: math.sin(2 * math.pi * cycle) * 1.2 * speed,
    headTilt: math.sin(4 * math.pi * cycle) * 2 * speed,
    // Diagonal pairs move together.
    nearFront: foot(st.nearFront, 0, 10),
    farBack: foot(st.farBack, 0, 8),
    farFront: foot(st.farFront, 0.5, 10),
    nearBack: foot(st.nearBack, 0.5, 8),
  );
  return KancilStance.lerp(trot, KancilStance.headDown, headDown);
}

/// The highest point of Kancil in [stance] (the tip of an ear), as a y
/// coordinate in the drawing's own coordinates.
double kancilTop(KancilStance stance) {
  final head = _headMatrix(stance);
  return [for (final tip in _earTips) MatrixUtils.transformPoint(head, tip).dy]
      .reduce(math.min);
}

Matrix4 _bodyMatrix(KancilStance stance) => Matrix4.identity()
  ..translateByDouble(stance.shift, stance.lift, 0, 1)
  ..translateByDouble(_bodyPivot.dx, _bodyPivot.dy, 0, 1)
  ..rotateZ(stance.tilt * math.pi / 180)
  ..translateByDouble(-_bodyPivot.dx, -_bodyPivot.dy, 0, 1);

Matrix4 _headMatrix(KancilStance stance) => _bodyMatrix(stance)
  ..translateByDouble(_shoulder.dx, _shoulder.dy, 0, 1)
  ..rotateZ(stance.headTilt * math.pi / 180)
  ..translateByDouble(-_shoulder.dx, -_shoulder.dy, 0, 1);

const _earTips = [Offset(148, 10), Offset(130, 20)];

/// Where Kancil's mouth is in [stance], in the drawing's own coordinates:
/// the place to hold something.
Offset kancilMouth(KancilStance stance) =>
    MatrixUtils.transformPoint(_headMatrix(stance), const Offset(186, 63));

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

  // The body turns about its middle, then moves; the neck and head turn
  // about the shoulder, on top of that.
  final body = _bodyMatrix(stance);
  final head = _headMatrix(stance);
  Offset at(Matrix4 m, Offset p) => MatrixUtils.transformPoint(m, p);

  final fold = stance.haunch.clamp(0.0, 1.0);
  // Folded under, the hind hooves (and the far front one, hidden behind
  // the near front leg) tuck away out of sight.
  final tucked = 1 - fold;
  final legs = [
    (_farBack, stance.farBack, stance.backBend, tucked),
    (_farFront, stance.farFront, stance.frontBend, tucked),
    (_nearBack, stance.nearBack, stance.backBend, tucked),
    (_nearFront, stance.nearFront, stance.frontBend, 1.0),
  ];
  final hooves = <List<Offset>>[];
  void leg(int i) {
    final (spec, ankle, bend, hoof) = legs[i];
    final shape = spec.shape(at(body, spec.hip), ankle, bend);
    final folded = spec.folded;
    facet(
      spec.color,
      folded == null || fold == 0
          ? shape.leg
          : [
              for (var j = 0; j < shape.leg.length; j++)
                Offset.lerp(shape.leg[j], at(body, folded[j]), fold)!,
            ],
    );
    if (hoof > 0.05) {
      final top = shape.hoof[0], top2 = shape.hoof[1];
      hooves.add([
        top,
        top2,
        Offset.lerp(top2, shape.hoof[2], hoof)!,
        Offset.lerp(top, shape.hoof[3], hoof)!,
      ]);
    }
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

/// Moves [canvas] so that what [paintKancil] and [paintKancilShadow] draw
/// next stands with Kancil's middle on [ground], at [scale] pixels per
/// drawing unit. A negative [facing] mirrors Kancil to face left; in
/// between, it is narrowed as if mid-turn.
void placeKancil(
  Canvas canvas,
  Offset ground,
  double scale, {
  double facing = 1,
}) {
  canvas.translate(ground.dx, ground.dy);
  canvas.scale(scale * facing, scale);
  canvas.translate(-KancilStance.centre, -KancilStance.ground);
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
      center: const Offset(KancilStance.centre, KancilStance.ground + 1),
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
    this.folded,
  });

  /// The leg folded flat under the lying body, as the six corners of
  /// [shape]'s leg, in the body's own coordinates. Null if the leg has no
  /// folded shape of its own.
  final List<Offset>? folded;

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

// Folded, a hind leg is a wedge from the rump down to the ground, as in a
// paper fold. The corners follow the order of _Leg.shape's outline.
const _nearBack = _Leg(
  hip: Offset(61, 103),
  upper: 23,
  lower: 26,
  widths: (13, 6, 4),
  color: _dark,
  folded: [
    Offset(54, 96),
    Offset(80, 112),
    Offset(98, 120),
    Offset(96, 121),
    Offset(60, 122),
    Offset(52, 106),
  ],
);
const _farBack = _Leg(
  hip: Offset(74, 106),
  upper: 23,
  lower: 26,
  widths: (9, 5, 4),
  color: _shade,
  folded: [
    Offset(70, 104),
    Offset(86, 108),
    Offset(100, 112),
    Offset(98, 121),
    Offset(80, 120),
    Offset(66, 118),
  ],
);
// Folded, a front leg lies flat and forward along the ground.
const _nearFront = _Leg(
  hip: Offset(132, 106),
  upper: 21,
  lower: 25,
  widths: (10, 5, 4),
  color: _mid,
  folded: [
    Offset(127, 106),
    Offset(150, 112),
    Offset(166, 118),
    Offset(166, 121),
    Offset(148, 122),
    Offset(130, 122),
  ],
);
const _farFront = _Leg(
  hip: Offset(142.5, 103),
  upper: 21,
  lower: 26,
  widths: (7, 4.5, 4),
  color: _shade,
  folded: [
    Offset(132, 108),
    Offset(148, 112),
    Offset(160, 117),
    Offset(160, 120),
    Offset(146, 121),
    Offset(134, 121),
  ],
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
