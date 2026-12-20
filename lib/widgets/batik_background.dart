// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// A faint kawung batik pattern, drawn as outlines only, that fades out from
/// the bottom left corner towards the middle of the screen.
///
/// Kawung is an everyday Javanese motif: four oval petals around a point,
/// repeated on a grid. The pattern ignores touches; put it behind content.
class BatikBackground extends StatelessWidget {
  const BatikBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: KawungPainter(
            color: colors.onSurfaceVariant,
            // Light lines on a dark surface stand out more, so go softer.
            strength: dark ? 0.2 : 0.32,
          ),
        ),
      ),
    );
  }
}

/// Paints the kawung grid, its lines fading with distance from the bottom
/// left corner.
class KawungPainter extends CustomPainter {
  const KawungPainter({required this.color, required this.strength});

  /// The colour of the lines, before fading.
  final Color color;

  /// The lines' opacity in the corner, from 0 to 1.
  final double strength;

  /// Distance between two motifs on the same row.
  static const cell = 72.8;

  // Petal sizes, relative to [cell].
  static const _petalOffset = cell * 0.25;
  static const _petalWidth = cell * 0.286;
  static const _petalHeight = cell * 0.464;

  /// The opacity of a motif at [point]: [strength] in the bottom left corner,
  /// fading to nothing 85% of the way across (and up) the screen.
  double opacityAt(Offset point, Size size) {
    final dx = point.dx / (size.width * 0.85);
    final dy = (size.height - point.dy) / (size.height * 0.85);
    final t = math.sqrt(dx * dx + dy * dy);
    if (t >= 1) return 0;
    // Quick at first, then a long soft tail, like the mockup.
    return t < 0.45
        ? strength * (1 - t / 0.45 * 0.69)
        : strength * 0.31 * (1 - (t - 0.45) / 0.55);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || strength <= 0) return;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..isAntiAlias = true;

    const half = cell / 2;
    final rows = (size.height / half).ceil() + 1;
    final columns = (size.width / cell).ceil() + 1;
    for (var row = 0; row <= rows; row++) {
      // Every other row is shifted by half a cell, so motifs sit on a
      // diagonal grid and their petals touch.
      final shift = row.isOdd ? half : 0.0;
      // Count rows up from the bottom so the corner always starts on a motif.
      final y = size.height - row * half;
      for (var column = 0; column <= columns; column++) {
        final center = Offset(column * cell + shift, y);
        final opacity = opacityAt(center, size);
        if (opacity <= 0.005) continue;
        paint.color = color.withValues(alpha: opacity);
        _motif(canvas, center, paint);
      }
    }
  }

  void _motif(Canvas canvas, Offset center, Paint paint) {
    canvas.drawCircle(center, 2.6, paint);
    for (var i = 0; i < 4; i++) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(i * math.pi / 2);
      canvas.drawOval(
        Rect.fromCenter(
          center: const Offset(0, -_petalOffset),
          width: _petalWidth,
          height: _petalHeight,
        ),
        paint,
      );
      // The small cross inside each petal.
      canvas.drawLine(
        const Offset(0, -_petalOffset - 7.8),
        const Offset(0, -_petalOffset + 7.8),
        paint,
      );
      canvas.drawLine(
        const Offset(-3.9, -_petalOffset),
        const Offset(3.9, -_petalOffset),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(KawungPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.strength != strength;
}
