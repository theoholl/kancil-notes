// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/main.dart';
import 'package:kancil/widgets/readable_width.dart';
import 'package:material_ui/material_ui.dart';

import 'system_bars_test.dart' show storeWithNotes;

/// A screen of [size], such as a tablet or a phone on its side.
void screen(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

void main() {
  test('content keeps to a readable width only on wide screens', () {
    expect(readableSide(400), 0);
    expect(readableSide(readableWidth), 0);
    expect(readableSide(1280), (1280 - readableWidth) / 2);
  });

  const sizes = {
    'small phone': Size(320, 640),
    'phone': Size(412, 915),
    'phone on its side': Size(915, 412),
    'half of a split tablet': Size(600, 900),
    'tablet': Size(800, 1280),
    'tablet on its side': Size(1280, 800),
  };

  for (final MapEntry(key: name, value: size) in sizes.entries) {
    testWidgets('the notes list and a note fit a $name', (tester) async {
      screen(tester, size);
      await tester.pumpWidget(KancilApp(store: storeWithNotes(3)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // On a phone on its side the greeting fills the screen at first.
      await tester.scrollUntilVisible(
        find.text('Note 0'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      final tile = tester.getRect(
        find.ancestor(of: find.text('Note 0'), matching: find.byType(InkWell)),
      );
      expect(tile.width, lessThanOrEqualTo(readableWidth));
      // Centred, so the margins either side match.
      expect(tile.left, moreOrLessEquals(size.width - tile.right));
      // The New note button sits by the notes, not at the far edge.
      final fab = tester.getRect(find.byType(FloatingActionButton));
      expect(fab.right, lessThanOrEqualTo(tile.right + 1));

      await tester.tap(find.text('Note 0'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // The sheet's paper, inside its margins.
      final sheet = tester.getRect(
        find
            .descendant(
              of: find.byKey(const Key('note-sheet')),
              matching: find.byType(CustomScrollView),
            )
            .first,
      );
      expect(sheet.width, lessThanOrEqualTo(readableWidth));
      expect(sheet.left, moreOrLessEquals(size.width - sheet.right));
      if (size.width <= readableWidth + 16) {
        // On a phone the sheet still fills the screen, as before.
        expect(sheet.left, 8);
      }
    });
  }
}
