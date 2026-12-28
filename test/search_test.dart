// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/main.dart';
import 'package:kancil/mascot/sniffing_kancil.dart';
import 'package:kancil/models/block.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/storage/note_store.dart';
import 'package:material_ui/material_ui.dart';

import 'support/memory_note_store.dart';

MemoryNoteStore storeWithNotes() {
  final store = MemoryNoteStore();
  void add(String id, String title, List<Block> blocks, int day) {
    store.files[id] = encodeNote(
      Note(
        id: id,
        title: title,
        blocks: blocks,
        created: DateTime(2026, 12, day),
      ),
    );
  }

  add('shop', 'Shopping', [
    ChecklistBlock(items: [ChecklistItem(text: 'Tempeh')]),
  ], 20);
  add('trip', 'Trip', [
    TableBlock(
      rows: [
        ['Mon', 'Borobudur'],
      ],
    ),
  ], 21);
  return store;
}

Future<void> openSearch(WidgetTester tester, MemoryNoteStore store) async {
  await tester.pumpWidget(KancilApp(store: store));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Search notes'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the search button shows on a first start', (tester) async {
    await tester.pumpWidget(KancilApp(store: MemoryNoteStore()));
    await tester.pumpAndSettle();
    expect(find.text('No notes yet'), findsOneWidget);
    expect(find.byTooltip('Search notes'), findsOneWidget);

    // With nothing to find, the search opens empty and says so.
    await tester.tap(find.byTooltip('Search notes'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('search-field')), 'durian');
    // Kancil keeps sniffing, so the screen never settles.
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('No notes match “durian”'), findsOneWidget);

    await tester.tap(find.byTooltip('Close search'));
    await tester.pumpAndSettle();
    expect(find.text('No notes yet'), findsOneWidget);
  });

  testWidgets('finds a note by a checklist item and opens it', (tester) async {
    await openSearch(tester, storeWithNotes());
    // With nothing typed yet, every note shows.
    expect(find.text('Shopping'), findsOneWidget);
    expect(find.text('Trip'), findsOneWidget);
    expect(find.text('New note'), findsNothing);

    await tester.enterText(find.byKey(const Key('search-field')), 'temp');
    await tester.pumpAndSettle();
    expect(find.text('1 note'), findsOneWidget);
    expect(find.text('Trip'), findsNothing);
    expect(find.text('Shopping'), findsOneWidget);
    expect(find.text('Tempeh', findRichText: true), findsOneWidget);

    await tester.tap(find.text('Shopping'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('note-title')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    // Back from the note, the search is still there.
    expect(find.byKey(const Key('search-field')), findsOneWidget);
    expect(find.text('1 note'), findsOneWidget);
  });

  testWidgets('finds a note by a table cell', (tester) async {
    await openSearch(tester, storeWithNotes());
    await tester.enterText(find.byKey(const Key('search-field')), 'borobudur');
    await tester.pumpAndSettle();
    expect(find.text('Trip'), findsOneWidget);
    expect(find.text('Shopping'), findsNothing);
  });

  testWidgets('Kancil sniffs around when nothing matches', (tester) async {
    await openSearch(tester, storeWithNotes());
    await tester.enterText(find.byKey(const Key('search-field')), 'durian');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('No notes match “durian”'), findsOneWidget);
    expect(find.byType(SniffingKancil), findsOneWidget);
    // It keeps sniffing, so the screen never settles.
    expect(tester.hasRunningAnimations, isTrue);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.byType(SniffingKancil), findsNothing);
    expect(find.text('Trip'), findsOneWidget);
  });

  testWidgets('with reduced motion, Kancil sniffs standing still', (
    tester,
  ) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: KancilApp(store: storeWithNotes()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Search notes'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('search-field')), 'durian');
    // Settles: nothing keeps moving.
    await tester.pumpAndSettle();
    expect(find.byType(SniffingKancil), findsOneWidget);
  });

  testWidgets('back closes the search', (tester) async {
    await openSearch(tester, storeWithNotes());
    await tester.enterText(find.byKey(const Key('search-field')), 'trip');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close search'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('search-field')), findsNothing);
    expect(find.text('New note'), findsOneWidget);
    expect(find.text('Shopping'), findsOneWidget);

    // So does the system back button.
    await tester.tap(find.byTooltip('Search notes'));
    await tester.pumpAndSettle();
    final popped = await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(popped, isTrue);
    expect(find.byKey(const Key('search-field')), findsNothing);
    expect(find.text('Kancil'), findsOneWidget);
  });

  test('the sniffing loop ends where it starts', () {
    final end = SniffingKancil.loop.inMilliseconds / 1000;
    final a = sniffAt(0), b = sniffAt(end - 1e-6);
    expect(b.x, closeTo(a.x, 1e-3));
    expect(b.facing, closeTo(a.facing, 1e-3));
    expect(b.headDown, closeTo(a.headDown, 1e-2));
  });
}
