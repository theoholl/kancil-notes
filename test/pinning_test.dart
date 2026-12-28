// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/main.dart';
import 'package:kancil/models/block.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/storage/note_store.dart';
import 'package:material_ui/material_ui.dart';

import 'support/memory_note_store.dart';

MemoryNoteStore storeWithNotes() {
  final store = MemoryNoteStore();
  void add(String id, String title, int day) {
    store.files[id] = encodeNote(
      Note(
        id: id,
        title: title,
        blocks: [TextBlock(text: '$title text')],
        created: DateTime(2026, 12, day),
      ),
    );
  }

  add('wifi', 'Wifi password', 1);
  add('soup', 'Soto recipe', 10);
  add('trip', 'Trip to Bromo', 20);
  return store;
}

/// The titles of the notes in the list, top to bottom, with the labels.
List<String> listed(WidgetTester tester) {
  const shown = {
    'Pinned',
    'Notes',
    'Wifi password',
    'Soto recipe',
    'Trip to Bromo',
  };
  final texts = tester
      .widgetList<Text>(find.byType(Text))
      .map((t) => t.data)
      .whereType<String>()
      .where(shown.contains)
      .toList();
  return texts;
}

void main() {
  testWidgets('a long press pins a note to the top, and unpins it', (
    tester,
  ) async {
    final store = storeWithNotes();
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();
    expect(listed(tester), [
      'Notes',
      'Trip to Bromo',
      'Soto recipe',
      'Wifi password',
    ]);
    final updated = (await store.load('wifi'))!.updated;

    await tester.longPress(find.text('Wifi password'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pin to top'));
    await tester.pumpAndSettle();
    expect(listed(tester), [
      'Pinned',
      'Wifi password',
      'Notes',
      'Trip to Bromo',
      'Soto recipe',
    ]);
    final saved = (await store.load('wifi'))!;
    expect(saved.isPinnedToTop, isTrue);
    // Pinning isn't an edit.
    expect(saved.updated, updated);

    await tester.longPress(find.text('Wifi password'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unpin'));
    await tester.pumpAndSettle();
    expect(listed(tester), [
      'Notes',
      'Trip to Bromo',
      'Soto recipe',
      'Wifi password',
    ]);
    expect((await store.load('wifi'))!.pinned, isNull);
  });

  testWidgets('a long press deletes a note, with an Undo bar', (tester) async {
    final store = storeWithNotes();
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();

    await tester.longPress(find.text('Soto recipe'));
    await tester.pumpAndSettle();
    expect(find.text('Pin to top'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(listed(tester), ['Notes', 'Trip to Bromo', 'Wifi password']);
    expect(find.text('Note deleted'), findsOneWidget);
    // The file stays until the bar has gone.
    expect(store.files.containsKey('soup'), isTrue);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(listed(tester), [
      'Notes',
      'Trip to Bromo',
      'Soto recipe',
      'Wifi password',
    ]);

    await tester.longPress(find.text('Soto recipe'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('Note deleted'), findsNothing);
    expect(store.files.containsKey('soup'), isFalse);
    expect(listed(tester), ['Notes', 'Trip to Bromo', 'Wifi password']);
  });

  testWidgets('a pinned note can be deleted from its long press too', (
    tester,
  ) async {
    final store = storeWithNotes();
    final wifi = (await store.load('wifi'))!..pinned = Note.topPin;
    await store.save(wifi);
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();

    await tester.longPress(find.text('Wifi password'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(listed(tester), ['Notes', 'Trip to Bromo', 'Soto recipe']);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(listed(tester), [
      'Pinned',
      'Wifi password',
      'Notes',
      'Trip to Bromo',
      'Soto recipe',
    ]);
  });

  testWidgets('an edited note moves up, but stays below the pinned ones', (
    tester,
  ) async {
    final store = storeWithNotes();
    final wifi = (await store.load('wifi'))!..pinned = Note.topPin;
    await store.save(wifi);
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Soto recipe'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Add lime');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(listed(tester), [
      'Pinned',
      'Wifi password',
      'Notes',
      'Soto recipe',
      'Trip to Bromo',
    ]);
  });
}
