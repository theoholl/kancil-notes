// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/main.dart';
import 'package:kancil/mascot/fetch_note_overlay.dart';
import 'package:kancil/mascot/wake_up_transition.dart';
import 'package:kancil/models/block.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/screens/note_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'support/memory_note_store.dart';

/// Taps and other interruptions in the middle of an animation.
void main() {
  late MemoryNoteStore store;

  setUp(() async {
    store = MemoryNoteStore();
    await store.save(
      Note(
        id: 'old',
        title: 'Older',
        blocks: [TextBlock(text: 'a')],
        updated: DateTime(2026, 1, 1),
      ),
    );
    await store.save(
      Note(
        id: 'new',
        title: 'Newer',
        blocks: [TextBlock(text: 'b')],
        updated: DateTime(2026, 2, 1),
      ),
    );
  });

  Future<void> frames(WidgetTester tester, int count) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  testWidgets('a deleted note can’t be opened from its closing place', (
    tester,
  ) async {
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();
    final place = tester.getCenter(find.text('Older'));
    await tester.tap(find.text('Older'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Note options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete note'));
    // The note screen has closed and the note is folding up, its place
    // still open.
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (find.text('Note deleted').evaluate().isNotEmpty) break;
    }
    await frames(tester, 3);
    expect(find.byType(NoteScreen), findsNothing);
    await tester.tapAt(place);
    await tester.pumpAndSettle();
    expect(find.byType(NoteScreen), findsNothing);
    // Undo still brings it back, file and all.
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(store.files.containsKey('old'), isTrue);
    expect(find.text('Older'), findsOneWidget);
  });

  testWidgets('Kancil keeps out of the search, and is gone when it closes', (
    tester,
  ) async {
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Older'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Note options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete note'));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (find.text('Note deleted').evaluate().isNotEmpty) break;
    }
    await frames(tester, 20);
    final overlay = find.byType(FetchNoteOverlay, skipOffstage: false);
    expect(tester.state<FetchNoteOverlayState>(overlay).isBusy, isTrue);
    await tester.tap(find.byTooltip('Search notes'));
    await tester.pump();
    // Hidden, but still on its way.
    expect(find.byType(FetchNoteOverlay), findsNothing);
    await frames(tester, 200);
    expect(tester.state<FetchNoteOverlayState>(overlay).isBusy, isFalse);
    await tester.tap(find.byTooltip('Close search'));
    await tester.pumpAndSettle();
    expect(find.byType(FetchNoteOverlay), findsOneWidget);
    expect(find.text('Older'), findsNothing);
  });

  group('during the welcome for the first note', () {
    Future<void> startWelcome(WidgetTester tester) async {
      await tester.pumpWidget(KancilApp(store: MemoryNoteStore()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New note'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('note-title')), 'First');
      await tester.pageBack();
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        if (find.byType(WakeUpTransition).evaluate().isNotEmpty) break;
      }
      expect(find.byType(WakeUpTransition), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 200));
    }

    testWidgets('the list that hasn’t faded in yet can’t be tapped', (
      tester,
    ) async {
      await startWelcome(tester);
      await tester.tapAt(
        tester.getCenter(find.text('First', skipOffstage: false).first),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NoteScreen), findsNothing);
      expect(find.byType(WakeUpTransition), findsNothing);
    });

    testWidgets('a search cuts it short instead of replaying it', (
      tester,
    ) async {
      await startWelcome(tester);
      // As if the search button were reached anyway, say by keyboard.
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.search).last,
          )
          .onPressed!();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close search'));
      await tester.pump();
      expect(find.byType(WakeUpTransition), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('First'), findsOneWidget);
    });
  });
}
