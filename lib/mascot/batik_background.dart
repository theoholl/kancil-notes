// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// A faint kawung batik pattern, drawn as outlines only, that fades out from
/// the bottom left corner towards the middle of the screen.
///
/// Kawung is an everyday Javanese motif: four almond-shaped petals around a
/// point, repeated on a grid so that the tips of neighbouring petals meet.
/// The pattern ignores touches; put it behind content.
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
            strength: dark ? 0.22 : 0.34,
          ),
        ),
      ),
    );
  }
}

/// Paints the kawung grid, fading smoothly with distance from the bottom
/// left corner.
class KawungPainter extends CustomPainter {
  const KawungPainter({required this.color, required this.strength});

  /// The colour of the lines, before fading.
  final Color color;

  /// The lines' opacity in the corner, from 0 to 1.
  final double strength;

  /// Distance between two flowers on the same row.
  static const cell = 84.0;

  static const _lineWidth = 0.8;

  // The fade is an ellipse around the bottom left corner: it reaches 80% of
  // the way across the screen and about half way up.
  static const _fadeWidth = 0.8;
  static const _fadeHeight = 0.5;
  static const _fadeStops = [0.0, 0.35, 0.7, 1.0];
  static const _fadeValues = [1.0, 0.55, 0.15, 0.0];

  /// How much of [strength] is left at [point], from 1 in the bottom left
  /// corner to 0 at the edge of the fade.
  static double fadeAt(Offset point, Size size) {
    final dx = point.dx / (size.width * _fadeWidth);
    final dy = (size.height - point.dy) / (size.height * _fadeHeight);
    final t = math.sqrt(dx * dx + dy * dy);
    for (var i = 1; i < _fadeStops.length; i++) {
      if (t <= _fadeStops[i]) {
        final f = (t - _fadeStops[i - 1]) / (_fadeStops[i] - _fadeStops[i - 1]);
        return ui.lerpDouble(_fadeValues[i - 1], _fadeValues[i], f)!;
      }
    }
    return 0;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || strength <= 0) return;
    final bounds = Offset.zero & size;

    // Draw the pattern at full strength, then fade it with a gradient mask,
    // so the fade is smooth across each line rather than per flower.
    canvas.saveLayer(bounds, Paint());
    _pattern(canvas, size);
    canvas.save();
    canvas.translate(0, size.height);
    final rx = size.width * _fadeWidth;
    final squash = size.height * _fadeHeight / rx;
    canvas.scale(1, squash);
    // Beyond the gradient's edge it stays at its last value, 0, which clears
    // the rest of the pattern.
    canvas.drawRect(
      Rect.fromLTRB(-1, -size.height / squash - 1, size.width + 1, 1),
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.radial(Offset.zero, rx, [
          for (final v in _fadeValues)
            const Color(0xFF000000).withValues(alpha: v),
        ], _fadeStops),
    );
    canvas.restore();
    canvas.restore();
  }

  void _pattern(Canvas canvas, Size size) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _lineWidth
      ..color = color.withValues(alpha: strength)
      ..isAntiAlias = true;
    final dot = Paint()..color = color.withValues(alpha: strength);

    const reach = cell * math.sqrt2 / 2;
    const gap = cell * 0.045;
    final petal = _almond(gap, reach - gap, cell * 0.17);
    final inner = _almond(
      gap + cell * 0.09,
      reach - gap - cell * 0.09,
      cell * 0.08,
    );

    final columns = (size.width / cell).ceil();
    final rows = (size.height / cell).ceil();
    // Count rows up from the bottom so the corner always starts on a flower.
    for (var row = 0; row <= rows; row++) {
      for (var column = 0; column <= columns; column++) {
        final center = Offset(column * cell, size.height - row * cell);
        // Skip flowers that the fade hides completely.
        if (fadeAt(center, size) == 0 &&
            fadeAt(center + const Offset(-cell, cell), size) == 0) {
          continue;
        }
        for (var i = 0; i < 4; i++) {
          canvas.save();
          canvas.translate(center.dx, center.dy);
          canvas.rotate(math.pi / 4 + i * math.pi / 2);
          canvas.drawPath(petal, line);
          canvas.drawPath(inner, line);
          canvas.restore();
          // Four small dots around the heart of the flower.
          final a = i * math.pi / 2;
          canvas.drawCircle(
            center + Offset(math.cos(a), math.sin(a)) * cell * 0.11,
            0.72,
            dot,
          );
        }
        // A dot in the middle of the space between four flowers.
        canvas.drawCircle(
          center + const Offset(cell / 2, -cell / 2),
          cell * 0.025,
          dot,
        );
      }
    }
  }

  /// A pointed oval along the x axis, from [start] to [end], whose control
  /// points sit [bulge] from the axis.
  static Path _almond(double start, double end, double bulge) {
    final middle = (start + end) / 2;
    return Path()
      ..moveTo(start, 0)
      ..quadraticBezierTo(middle, -bulge, end, 0)
      ..quadraticBezierTo(middle, bulge, start, 0)
      ..close();
  }

  @override
  bool shouldRepaint(KawungPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.strength != strength;
}
