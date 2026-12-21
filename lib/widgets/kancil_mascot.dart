// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

import 'package:material_ui/material_ui.dart';

/// How Kancil is posed.
enum KancilPose {
  /// Standing, looking ahead.
  standing,

  /// Lying down with its legs folded and eyes closed, waiting.
  resting,
}

/// Kancil the mouse-deer, folded from paper.
///
/// Drawn in code from flat facets, so it stays sharp at any size and needs
/// no image asset. The mouse-deer faces right.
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

  @override
  Widget build(BuildContext context) {
    final drawing = _drawings[pose]!;
    final box = drawing.viewBox;
    return Semantics(
      label: pose == KancilPose.resting
          ? 'Kancil, an origami mouse-deer, resting'
          : 'Kancil, an origami mouse-deer',
      image: true,
      child: CustomPaint(
        size: Size(width, width * box.height / box.width),
        painter: _KancilPainter(drawing: drawing, shadow: shadow),
      ),
    );
  }
}

// A paper palette: one tone per fold angle.
const _light = Color(0xFFD59A66);
const _mid = Color(0xFFB47A4A);
const _dark = Color(0xFF8A5733);
const _shade = Color(0xFF683F24);
const _cream = Color(0xFFF4E4CB);
const _creamShade = Color(0xFFE2CBA8);
const _ink = Color(0xFF3A2416);

/// One pose: its facets, the part of the coordinate space it fills, and
/// where its eye and shadow go.
class _Drawing {
  const _Drawing({
    required this.viewBox,
    required this.facets,
    required this.eye,
    required this.eyeClosed,
    required this.shadow,
  });

  final Rect viewBox;
  final List<_Facet> facets;
  final Offset eye;
  final bool eyeClosed;
  final Rect shadow;
}

const _drawings = {
  KancilPose.standing: _Drawing(
    viewBox: Rect.fromLTWH(28, 4, 174, 156),
    facets: _standing,
    eye: Offset(170, 44),
    eyeClosed: false,
    shadow: Rect.fromLTWH(43, 151, 124, 8),
  ),
  KancilPose.resting: _Drawing(
    viewBox: Rect.fromLTWH(30, 36, 172, 126),
    facets: _resting,
    eye: Offset(167.2, 72.1),
    eyeClosed: true,
    shadow: Rect.fromLTWH(43, 151, 130, 8),
  ),
};

class _Facet {
  const _Facet(this.color, this.points);

  final Color color;
  final List<Offset> points;
}

// Back to front: far legs, tail, body, near legs, hooves, neck, head, ears.
const _standing = [
  _Facet(_shade, [
    Offset(70, 106),
    Offset(79, 108),
    Offset(75, 128),
    Offset(80, 150),
    Offset(76, 150),
    Offset(69, 128),
  ]),
  _Facet(_shade, [
    Offset(139, 104),
    Offset(146, 102),
    Offset(143, 150),
    Offset(139, 150),
  ]),
  _Facet(_dark, [Offset(47, 82), Offset(56, 74), Offset(38, 70)]),
  _Facet(_light, [Offset(55, 72), Offset(100, 64), Offset(98, 113)]),
  _Facet(_mid, [Offset(55, 72), Offset(98, 113), Offset(66, 110)]),
  _Facet(_dark, [Offset(55, 72), Offset(66, 110), Offset(44, 90)]),
  _Facet(_mid, [Offset(100, 64), Offset(138, 68), Offset(136, 110)]),
  _Facet(_light, [Offset(100, 64), Offset(136, 110), Offset(98, 113)]),
  _Facet(_dark, [Offset(138, 68), Offset(152, 96), Offset(136, 110)]),
  _Facet(_dark, [
    Offset(54, 100),
    Offset(70, 110),
    Offset(64, 126),
    Offset(68, 150),
    Offset(64, 150),
    Offset(57, 126),
  ]),
  _Facet(_mid, [
    Offset(127, 106),
    Offset(137, 108),
    Offset(132, 150),
    Offset(128, 150),
  ]),
  _Facet(_ink, [
    Offset(64, 150),
    Offset(68, 150),
    Offset(69, 154),
    Offset(63, 154),
  ]),
  _Facet(_ink, [
    Offset(76, 150),
    Offset(80, 150),
    Offset(81, 154),
    Offset(75, 154),
  ]),
  _Facet(_ink, [
    Offset(128, 150),
    Offset(132, 150),
    Offset(133, 154),
    Offset(127, 154),
  ]),
  _Facet(_ink, [
    Offset(139, 150),
    Offset(143, 150),
    Offset(144, 154),
    Offset(138, 154),
  ]),
  _Facet(_mid, [Offset(138, 68), Offset(144, 42), Offset(162, 62)]),
  _Facet(_dark, [Offset(138, 68), Offset(162, 62), Offset(152, 96)]),
  _Facet(_cream, [Offset(162, 62), Offset(152, 96), Offset(154, 78)]),
  _Facet(_light, [Offset(144, 42), Offset(158, 26), Offset(162, 62)]),
  _Facet(_mid, [Offset(158, 26), Offset(196, 56), Offset(162, 62)]),
  _Facet(_creamShade, [Offset(162, 62), Offset(196, 56), Offset(170, 72)]),
  _Facet(_shade, [Offset(153, 33), Offset(143, 41), Offset(130, 20)]),
  _Facet(_dark, [Offset(160, 29), Offset(147, 37), Offset(148, 10)]),
  _Facet(_light, [Offset(160, 29), Offset(153, 33), Offset(148, 10)]),
  _Facet(_ink, [Offset(191, 53), Offset(197, 56), Offset(191, 59)]),
];

// The same paper folded into a resting pose: legs tucked under, head
// tilted, eyes closed.
const _resting = [
  _Facet(_shade, [
    Offset(70, 134),
    Offset(100, 142),
    Offset(96, 152),
    Offset(66, 148),
  ]),
  _Facet(_dark, [Offset(47, 112), Offset(56, 104), Offset(38, 100)]),
  _Facet(_light, [Offset(55, 102), Offset(100, 94), Offset(98, 143)]),
  _Facet(_mid, [Offset(55, 102), Offset(98, 143), Offset(66, 140)]),
  _Facet(_dark, [Offset(55, 102), Offset(66, 140), Offset(44, 120)]),
  _Facet(_mid, [Offset(100, 94), Offset(138, 98), Offset(136, 140)]),
  _Facet(_light, [Offset(100, 94), Offset(136, 140), Offset(98, 143)]),
  _Facet(_dark, [Offset(138, 98), Offset(152, 126), Offset(136, 140)]),
  _Facet(_dark, [
    Offset(52, 126),
    Offset(72, 140),
    Offset(98, 150),
    Offset(60, 152),
  ]),
  _Facet(_mid, [
    Offset(126, 136),
    Offset(150, 142),
    Offset(168, 152),
    Offset(130, 152),
  ]),
  _Facet(_ink, [Offset(164, 149), Offset(171, 152), Offset(165, 154)]),
  _Facet(_mid, [Offset(138, 98), Offset(144, 72), Offset(162, 92)]),
  _Facet(_dark, [Offset(138, 98), Offset(162, 92), Offset(152, 126)]),
  _Facet(_cream, [Offset(162, 92), Offset(152, 126), Offset(154, 108)]),
  _Facet(_light, [
    Offset(141.1, 72.8),
    Offset(153.4, 55.4),
    Offset(161.1, 90.8),
  ]),
  _Facet(_mid, [Offset(153.4, 55.4), Offset(194.3, 81.3), Offset(161.1, 90.8)]),
  _Facet(_creamShade, [
    Offset(161.1, 90.8),
    Offset(194.3, 81.3),
    Offset(170.1, 99.9),
  ]),
  _Facet(_shade, [Offset(149.1, 62.9), Offset(140, 71.9), Offset(124.9, 52.4)]),
  _Facet(_dark, [
    Offset(155.7, 58.2),
    Offset(143.6, 67.5),
    Offset(141.7, 40.5),
  ]),
  _Facet(_light, [
    Offset(155.7, 58.2),
    Offset(149.1, 62.9),
    Offset(141.7, 40.5),
  ]),
  _Facet(_ink, [Offset(189, 78.8), Offset(195.3, 81.2), Offset(189.6, 84.8)]),
];

class _KancilPainter extends CustomPainter {
  const _KancilPainter({required this.drawing, required this.shadow});

  final _Drawing drawing;
  final bool shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final box = drawing.viewBox;
    canvas.save();
    canvas.scale(size.width / box.width);
    canvas.translate(-box.left, -box.top);

    if (shadow) {
      canvas.drawOval(drawing.shadow, Paint()..color = const Color(0x1F000000));
    }

    final fill = Paint()..style = PaintingStyle.fill;
    // A hairline in the same colour hides seams between neighbouring facets.
    final seam = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6
      ..strokeJoin = StrokeJoin.round;
    for (final facet in drawing.facets) {
      final path = Path()..addPolygon(facet.points, true);
      canvas.drawPath(path, fill..color = facet.color);
      canvas.drawPath(path, seam..color = facet.color);
    }

    final eye = drawing.eye;
    if (drawing.eyeClosed) {
      // A sleepy, curved line.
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
      // An open eye, with a glint.
      canvas.drawCircle(eye, 3.6, Paint()..color = _ink);
      canvas.drawCircle(
        eye + const Offset(1.2, -1.2),
        1.1,
        Paint()..color = const Color(0xFFFFFFFF),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_KancilPainter oldDelegate) =>
      oldDelegate.drawing != drawing || oldDelegate.shadow != shadow;
}
