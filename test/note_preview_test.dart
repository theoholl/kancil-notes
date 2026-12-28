// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/models/block.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/models/note_preview.dart';
import 'package:kancil/storage/note_store.dart';
import 'package:kancil/widgets/note_preview_text.dart';
import 'package:material_ui/material_ui.dart';

ChecklistBlock checklist(Map<String, bool> items) => ChecklistBlock(
  items: [
    for (final e in items.entries) ChecklistItem(text: e.key, checked: e.value),
  ],
);

void main() {
  group('Checklist previews', () {
    test('show the open tasks and how many are done', () {
      final note = Note(
        id: 'n',
        title: 'Groceries',
        blocks: [
          checklist({'Tempeh': true, 'Kecap manis': false, 'Limes': false}),
        ],
      );
      final parts = note.richPreview.single.parts;
      expect(parts.first, isA<PreviewProgress>());
      expect(parts.whereType<PreviewTask>().map((t) => t.text), [
        'Kecap manis',
        'Limes',
      ]);
      expect(note.preview, '1 of 3 done · Kecap manis, Limes');
    });

    test('say nothing done until something is', () {
      final note = Note(
        id: 'n',
        title: 'Groceries',
        blocks: [
          checklist({'Tempeh': false, 'Limes': false}),
        ],
      );
      expect(note.preview, 'Tempeh, Limes');
    });

    test('say when everything is done', () {
      final note = Note(
        id: 'n',
        title: 'Groceries',
        blocks: [
          checklist({'Tempeh': true, 'Limes': true, '': false}),
        ],
      );
      expect(note.preview, 'All 2 done');
      expect(
        Note(
          id: 'n',
          title: 'x',
          blocks: [
            checklist({'Tempeh': true}),
          ],
        ).preview,
        'Done',
      );
    });

    test('leave out the task shown as the title, but still count it', () {
      final note = Note(
        id: 'n',
        blocks: [
          checklist({'Milk': false, 'Bread': true, 'Eggs': false}),
        ],
      );
      expect(note.displayTitle, 'Milk');
      expect(note.preview, '1 of 3 done · Eggs');
    });
  });

  group('Table previews', () {
    test('keep rows apart and mark the header row', () {
      final note = Note(
        id: 'n',
        title: 'Runs',
        blocks: [
          TableBlock(
            header: true,
            rows: [
              ['Day', 'km'],
              ['Mon', '5'],
              ['', ''],
              ['Wed', '7'],
            ],
          ),
        ],
      );
      final rows = note.richPreview.single.parts.cast<PreviewRow>();
      expect(rows.map((r) => r.header), [true, false, false]);
      expect(note.preview, 'Day · km | Mon · 5 | Wed · 7');
    });

    test('leave out the row shown as the title', () {
      final note = Note(
        id: 'n',
        blocks: [
          TableBlock(
            rows: [
              ['', ''],
              ['Mon', '5'],
              ['Wed', '7'],
            ],
          ),
        ],
      );
      expect(note.displayTitle, 'Mon · 5');
      expect(note.preview, 'Wed · 7');
    });
  });

  group('Text previews', () {
    test('keep bullets and run paragraphs on', () {
      final note = Note(
        id: 'n',
        title: 'Plan',
        blocks: [
          TextBlock(text: 'Before we start,\nwe need to\n• clean up\n• ask'),
          TextBlock(text: 'Then go.'),
        ],
      );
      final parts = note.richPreview.single.parts;
      expect(parts.map((p) => p.runtimeType), [
        PreviewText,
        PreviewBullet,
        PreviewBullet,
        PreviewText,
      ]);
      expect(
        note.preview,
        'Before we start, we need to • clean up • ask Then go.',
      );
    });

    test('a checklist or table starts a line of its own', () {
      final note = Note(
        id: 'n',
        title: 'Trip',
        blocks: [
          TextBlock(text: 'Pack light.'),
          checklist({'Passport': false}),
          TableBlock(
            rows: [
              ['Fri', 'Bromo'],
            ],
          ),
          TextBlock(text: 'Have fun.'),
        ],
      );
      expect(note.preview, 'Pack light.\nPassport\nFri · Bromo\nHave fun.');
    });
  });

  group('Pinned notes', () {
    test('keep their pin in the file', () {
      final note = Note(id: 'n', title: 'Wifi', pinned: Note.topPin);
      final again = Note.fromJson('n', note.toJson());
      expect(note.toJson()['pinned'], 'top');
      expect(again.isPinnedToTop, isTrue);
      expect(again.isQuickTodo, isFalse);
    });

    test('come first in the list, then the most recently changed', () {
      Note at(String id, int day, {bool pinned = false}) => Note(
        id: id,
        updated: DateTime(2026, 12, day),
        pinned: pinned ? Note.topPin : null,
      );
      final notes = inListOrder([
        at('old', 1),
        at('wifi', 2, pinned: true),
        at('new', 20),
        at('door', 5, pinned: true),
      ]);
      expect(notes.map((n) => n.id), ['door', 'wifi', 'new', 'old']);
      expect(listPlaceFor(at('pin', 3, pinned: true), notes), 1);
      expect(listPlaceFor(at('mid', 10), notes), 3);
      expect(listPlaceFor(at('newest', 21), notes), 2);
    });
  });

  testWidgets('a long checklist preview is cut off at two lines', (
    tester,
  ) async {
    final note = Note(
      id: 'n',
      title: 'Groceries',
      blocks: [
        checklist({for (var i = 0; i < 40; i++) 'Item number $i': i.isEven}),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(width: 300, child: NotePreviewText(note.richPreview)),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final text = tester.widget<Text>(find.byType(Text).first);
    expect(text.maxLines, 2);
    expect(tester.getSize(find.byType(NotePreviewText)).height, lessThan(60));
  });
}
