// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/main.dart';

import 'support/memory_note_store.dart';

import 'package:kancil/mascot/batik_background.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const size = Size(400, 800);
  double fade(Offset p) => KawungPainter.fadeAt(p, size);

  test('the pattern is strongest in the bottom left corner', () {
    expect(fade(const Offset(0, 800)), 1);
    expect(fade(const Offset(100, 650)), inExclusiveRange(0, 1));
  });

  test('the pattern is gone in the top right corner', () {
    expect(fade(const Offset(400, 0)), 0);
    expect(fade(const Offset(0, 0)), 0);
    expect(fade(const Offset(400, 800)), 0);
  });

  test('the pattern fades steadily away from the corner', () {
    var last = 1.0;
    for (var i = 0; i <= 20; i++) {
      final o = fade(Offset(i * 17.0, 800 - i * 20.0));
      expect(o, lessThanOrEqualTo(last));
      last = o;
    }
  });

  testWidgets('the home screen shows the batik background', (tester) async {
    await tester.pumpWidget(KancilApp(store: MemoryNoteStore()));
    await tester.pumpAndSettle();
    expect(find.byType(BatikBackground), findsOneWidget);
  });
}
