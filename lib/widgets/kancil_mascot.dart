// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

import 'package:material_ui/material_ui.dart';

/// Kancil the mouse-deer, folded from paper.
///
/// Drawn in code from flat facets, so it stays sharp at any size and needs
/// no image asset. The mouse-deer faces right.
class KancilMascot extends StatelessWidget {
  const KancilMascot({super.key, this.width = 120, this.shadow = true});

  /// The drawing's width. Its height follows from [aspectRatio].
  final double width;

  /// Whether to draw a soft shadow under the hooves.
  final bool shadow;

  static final aspectRatio = _viewBox.width / _viewBox.height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Kancil, an origami mouse-deer',
      image: true,
      child: CustomPaint(
        size: Size(width, width / aspectRatio),
        painter: _KancilPainter(shadow: shadow),
      ),
    );
  }
}

// The part of the drawing's coordinate space that holds the mouse-deer.
const _viewBox = Rect.fromLTWH(28, 4, 174, 156);

// A paper palette: one tone per fold angle.
const _light = Color(0xFFD59A66);
const _mid = Color(0xFFB47A4A);
const _dark = Color(0xFF8A5733);
const _shade = Color(0xFF683F24);
const _cream = Color(0xFFF4E4CB);
const _creamShade = Color(0xFFE2CBA8);
const _ink = Color(0xFF3A2416);

class _Facet {
  const _Facet(this.color, this.points);

  final Color color;
  final List<Offset> points;
}

// Back to front: far legs, tail, body, near legs, hooves, neck, head, ears.
const _facets = [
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

class _KancilPainter extends CustomPainter {
  const _KancilPainter({required this.shadow});

  final bool shadow;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / _viewBox.width);
    canvas.translate(-_viewBox.left, -_viewBox.top);

    if (shadow) {
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(105, 155), width: 124, height: 8),
        Paint()..color = const Color(0x1F000000),
      );
    }

    final fill = Paint()..style = PaintingStyle.fill;
    // A hairline in the same colour hides seams between neighbouring facets.
    final seam = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6
      ..strokeJoin = StrokeJoin.round;
    for (final facet in _facets) {
      final path = Path()..addPolygon(facet.points, true);
      canvas.drawPath(path, fill..color = facet.color);
      canvas.drawPath(path, seam..color = facet.color);
    }

    // The eye, with a glint.
    canvas.drawCircle(const Offset(170, 44), 3.6, Paint()..color = _ink);
    canvas.drawCircle(
      const Offset(171.2, 42.8),
      1.1,
      Paint()..color = const Color(0xFFFFFFFF),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_KancilPainter oldDelegate) =>
      oldDelegate.shadow != shadow;
}
