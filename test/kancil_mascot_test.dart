// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/mascot/kancil_mascot.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('blending two stances starts and ends on them', () {
    const a = KancilStance.resting;
    const b = KancilStance.standing;
    final start = KancilStance.lerp(a, b, 0);
    final end = KancilStance.lerp(a, b, 1);
    expect(start.lift, a.lift);
    expect(start.nearBack, a.nearBack);
    expect(end.eyeOpen, b.eyeOpen);
    expect(end.farFront, b.farFront);
    expect(KancilStance.lerp(a, b, 0.5).lift, (a.lift + b.lift) / 2);
  });

  testWidgets('every stance paints', (tester) async {
    for (final stance in [
      KancilStance.resting,
      KancilStance.standing,
      KancilStance.crouch,
      KancilStance.pushOff,
      KancilStance.flying,
      KancilStance.reach,
      KancilStance.land,
    ]) {
      await tester.pumpWidget(
        CustomPaint(size: const Size(200, 160), painter: _Stance(stance)),
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('both poses keep their proportions', (tester) async {
    for (final pose in KancilPose.values) {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: KancilMascot(width: 172, pose: pose)),
        ),
      );
      final box = KancilMascot.viewBoxOf(pose);
      expect(
        tester.getSize(find.byType(KancilMascot)).height,
        closeTo(172 * box.height / box.width, 0.01),
      );
    }
  });
}

class _Stance extends CustomPainter {
  _Stance(this.stance);
  final KancilStance stance;

  @override
  void paint(Canvas canvas, Size size) => paintKancil(canvas, stance);

  @override
  bool shouldRepaint(_Stance oldDelegate) => oldDelegate.stance != stance;
}
