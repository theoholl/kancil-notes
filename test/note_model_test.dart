// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/models/block.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/storage/note_store.dart';

void main() {
  group('Note JSON', () {
    test('round-trips title and text blocks', () {
      final note = Note(
        id: 'n1',
        title: 'Groceries & ideas',
        blocks: [
          TextBlock(text: 'Things for the weekend.'),
          TextBlock(text: 'Second block'),
        ],
      );
      final copy = decodeNote('n1', encodeNote(note))!;
      expect(copy.title, 'Groceries & ideas');
      expect(copy.blocks.map((b) => (b as TextBlock).text), [
        'Things for the weekend.',
        'Second block',
      ]);
      expect(copy.created.toUtc(), note.created.toUtc());
    });

    test('writes the format from the plan, without in-memory ids', () {
      final note = Note(
        id: 'n1',
        title: 'T',
        blocks: [TextBlock(text: 'Hi')],
      );
      final json = jsonDecode(encodeNote(note)) as Map<String, dynamic>;
      expect(json['version'], Note.formatVersion);
      expect(json['blocks'], [
        {'type': 'text', 'text': 'Hi'},
      ]);
      expect(json.containsKey('id'), isFalse);
    });

    test('keeps blocks and fields it does not understand', () {
      const source = '''
      {
        "title": "Groceries",
        "blocks": [
          { "type": "text", "text": "Hello", "align": "center" },
          { "type": "drawing", "strokes": [ [0, 0, 10, 10] ] }
        ]
      }''';
      final note = decodeNote('n', source)!;
      expect(note.blocks[0], isA<TextBlock>());
      expect(note.blocks[1], isA<UnknownBlock>());
      expect(note.blocks[1].type, 'drawing');

      final again = jsonDecode(encodeNote(note)) as Map<String, dynamic>;
      expect(again['blocks'][0]['align'], 'center');
      expect(again['blocks'][1], {
        'type': 'drawing',
        'strokes': [
          [0, 0, 10, 10],
        ],
      });
    });

    test('reads and writes checklists in the plan format', () {
      const source = '''
      {
        "title": "Groceries",
        "blocks": [
          { "type": "checklist", "items": [
            { "text": "Milk", "checked": true },
            { "text": "Bread", "checked": false, "due": "2026-12-24" }
          ]}
        ]
      }''';
      final note = decodeNote('n', source)!;
      final list = note.blocks.single as ChecklistBlock;
      expect(list.items.map((i) => i.text), ['Milk', 'Bread']);
      expect(list.items.map((i) => i.checked), [true, false]);

      final again = jsonDecode(encodeNote(note)) as Map<String, dynamic>;
      expect(again['blocks'], [
        {
          'type': 'checklist',
          'items': [
            {'text': 'Milk', 'checked': true},
            {'text': 'Bread', 'checked': false, 'due': '2026-12-24'},
          ],
        },
      ]);
    });

    test('an empty checklist still gets one item', () {
      final note = decodeNote('n', '{"blocks":[{"type":"checklist"}]}')!;
      expect((note.blocks.single as ChecklistBlock).items, hasLength(1));
    });

    test('returns null for a damaged file', () {
      expect(decodeNote('x', '{not json'), isNull);
      expect(decodeNote('x', '[1, 2]'), isNull);
    });
  });

  group('Block operations', () {
    late Note note;
    late List<TextBlock> b;

    setUp(() {
      b = [TextBlock(text: 'a'), TextBlock(text: 'b'), TextBlock(text: 'c')];
      note = Note(id: 'n', blocks: List.of(b));
    });

    List<String> texts() =>
        note.blocks.map((x) => (x as TextBlock).text).toList();

    test('insert at end and at a position', () {
      note.insertBlock(TextBlock()).text = 'd';
      note.insertBlock(TextBlock(), 0).text = 'z';
      expect(texts(), ['z', 'a', 'b', 'c', 'd']);
    });

    test('remove returns the old index', () {
      expect(note.removeBlock(b[1].id), 1);
      expect(note.removeBlock('missing'), -1);
      expect(texts(), ['a', 'c']);
    });

    test('move down, up and past the end', () {
      note.moveBlock(0, 2);
      expect(texts(), ['b', 'c', 'a']);
      note.moveBlock(2, 0);
      expect(texts(), ['a', 'b', 'c']);
      note.moveBlock(0, 99);
      expect(texts(), ['b', 'c', 'a']);
    });
  });

  group('Checklist operations', () {
    test('split moves the text after the cursor to a new item', () {
      final list = ChecklistBlock(items: [ChecklistItem(text: 'MilkBread')]);
      final next = list.splitItem(0, 4);
      expect(list.items.map((i) => i.text), ['Milk', 'Bread']);
      expect(list.items[1], same(next));
      expect(next.checked, isFalse);
    });

    test('move item', () {
      final list = ChecklistBlock(
        items: [
          ChecklistItem(text: 'a'),
          ChecklistItem(text: 'b'),
          ChecklistItem(text: 'c'),
        ],
      );
      list.moveItem(0, 2);
      expect(list.items.map((i) => i.text), ['b', 'c', 'a']);
    });

    test('remove keeps at least one item', () {
      final list = ChecklistBlock(
        items: [
          ChecklistItem(text: 'a'),
          ChecklistItem(text: 'b'),
        ],
      );
      expect(list.removeItem(0), isTrue);
      expect(list.removeItem(0), isFalse);
      expect(list.items.single.text, 'b');
    });
  });

  group('Display', () {
    test('uses checklist items for title and preview', () {
      final note = Note(
        id: 'n',
        blocks: [
          ChecklistBlock(
            items: [
              ChecklistItem(text: 'Milk'),
              ChecklistItem(text: 'Bread'),
            ],
          ),
        ],
      );
      expect(note.displayTitle, 'Milk');
      expect(note.preview, 'Bread');
      expect(Note(id: 'n', blocks: [ChecklistBlock()]).isBlank, isTrue);
    });

    test('uses title, then first line, then Untitled', () {
      expect(Note(id: 'n', title: ' Hi ').displayTitle, 'Hi');
      expect(
        Note(
          id: 'n',
          blocks: [TextBlock(text: 'First\nSecond')],
        ).displayTitle,
        'First',
      );
      expect(Note(id: 'n', blocks: [TextBlock()]).displayTitle, 'Untitled');
    });

    test('preview skips the line already used as the title', () {
      final note = Note(
        id: 'n',
        blocks: [
          TextBlock(text: 'First\nSecond'),
          TextBlock(text: 'Third'),
        ],
      );
      expect(note.preview, 'Second Third');
    });

    test('blank notes', () {
      expect(Note.empty().isBlank, isTrue);
      expect(
        Note(
          id: 'n',
          blocks: [TextBlock(text: 'x')],
        ).isBlank,
        isFalse,
      );
      expect(Note(id: 'n', title: 'x').isBlank, isFalse);
    });

    test('note ids are unique and file-name safe', () {
      final ids = {for (var i = 0; i < 200; i++) newNoteId()};
      expect(ids.length, 200);
      expect(ids.every((id) => RegExp(r'^[0-9a-z-]+$').hasMatch(id)), isTrue);
    });
  });

  group('damaged and newer files', () {
    test('a field of the wrong type is ignored, not fatal', () async {
      final note = decodeNote('n', '''
        { "title": 5, "created": 7, "blocks": [
          { "type": "text", "text": ["no"] },
          { "type": "checklist", "items": [{ "text": 3, "checked": true }] },
          { "type": "image", "caption": false,
            "images": [{ "file": "images/a.jpg", "width": "100" }] } ] }''')!;
      expect(note.title, '');
      expect((note.blocks[0] as TextBlock).text, '');
      expect((note.blocks[1] as ChecklistBlock).items.single.text, '');
      final image = note.blocks[2] as ImageBlock;
      expect(image.caption, '');
      expect(image.images.single.width, isNull);
    });

    test('a file that still cannot be read is skipped', () {
      expect(decodeNote('n', '{"blocks": "nope"}'), isNotNull);
      expect(decodeNote('n', '[1, 2]'), isNull);
      expect(decodeNote('n', '{ not json'), isNull);
    });

    test('keeps top-level fields it does not know', () {
      final note = decodeNote(
        'n',
        '{"version": 1, "title": "t", "tags": ["home"], "blocks": []}',
      )!;
      final json = jsonDecode(encodeNote(note)) as Map<String, dynamic>;
      expect(json['tags'], ['home']);
      expect(json['version'], Note.formatVersion);
    });

    test('knows a note from a newer format version', () {
      expect(decodeNote('n', '{"blocks": []}')!.isFromNewerVersion, isFalse);
      final newer = decodeNote(
        'n',
        '{"version": ${Note.formatVersion + 1}, "blocks": []}',
      )!;
      expect(newer.isFromNewerVersion, isTrue);
    });
  });
}
