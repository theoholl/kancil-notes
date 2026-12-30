// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/models/block.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/screens/note_screen.dart';
import 'package:kancil/storage/note_store.dart';

import 'support/memory_note_store.dart';

import 'package:kancil/widgets/blocks/table_block_editor.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kancil/editing/note_editor.dart';

Future<void> waitForSave(WidgetTester tester) async {
  await tester.pump(NoteEditor.saveDelay + const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

Map<String, dynamic> savedBlock(MemoryNoteStore store, String id, int i) =>
    Map<String, dynamic>.from(
      ((jsonDecode(store.files[id]!) as Map)['blocks'] as List)[i] as Map,
    );

/// The text fields of the table's cells, row by row.
Finder cells() => find.descendant(
  of: find.byType(TableBlockEditor),
  matching: find.byType(TextField),
);

String cellText(WidgetTester tester, int index) =>
    tester.widget<TextField>(cells().at(index)).controller!.text;

bool cellHasFocus(WidgetTester tester, int index) =>
    tester.widget<TextField>(cells().at(index)).focusNode!.hasFocus;

const rowTab = Key('table-row-tab');
const columnTab = Key('table-column-tab');

/// Opens the menu of the focused cell's row or column tab and taps [item].
Future<void> useTab(WidgetTester tester, Key tab, Key item) async {
  await tester.tap(find.byKey(tab));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(item));
  await tester.pumpAndSettle();
}

void main() {
  group('TableBlock JSON', () {
    test('round-trips rows and the header', () {
      final note = Note(
        id: 'n',
        blocks: [
          TableBlock(
            rows: [
              ['Item', 'Qty'],
              ['Milk', '1 l'],
            ],
            header: true,
          ),
        ],
      );
      final json = jsonDecode(encodeNote(note)) as Map<String, dynamic>;
      expect(json['blocks'], [
        {
          'type': 'table',
          'header': true,
          'rows': [
            ['Item', 'Qty'],
            ['Milk', '1 l'],
          ],
        },
      ]);
      final copy = decodeNote('n', encodeNote(note))!.blocks.single;
      expect(copy, isA<TableBlock>());
      expect((copy as TableBlock).header, isTrue);
      expect(copy.rows[1], ['Milk', '1 l']);
    });

    test(
      'fills short rows, reads numbers as text and keeps unknown fields',
      () {
        final block =
            decodeNote(
                  'n',
                  '''
      { "blocks": [ { "type": "table", "align": "wide",
        "rows": [ ["A", "B", "C"], ["x"], [1, null, true] ] } ] }''',
                )!.blocks.single
                as TableBlock;
        expect(block.header, isFalse);
        expect(block.rows, [
          ['A', 'B', 'C'],
          ['x', '', ''],
          ['1', '', 'true'],
        ]);
        expect(block.toJson()['align'], 'wide');
        expect(block.toJson().containsKey('header'), isFalse);
      },
    );

    test('a table without cells stays as it was', () {
      final note = decodeNote(
        'n',
        '''
      { "blocks": [ { "type": "table", "rows": [] }, { "type": "table" } ] }''',
      )!;
      expect(note.blocks, everyElement(isA<UnknownBlock>()));
    });

    test('rows and columns are added and removed, never the last one', () {
      final t = TableBlock(
        rows: [
          ['a', 'b'],
          ['c', 'd'],
        ],
      );
      t.insertRow(1);
      expect(t.rows, [
        ['a', 'b'],
        ['', ''],
        ['c', 'd'],
      ]);
      t.insertColumn(2);
      expect(t.rows.first, ['a', 'b', '']);
      expect(t.removeColumn(0), ['a', '', 'c']);
      expect(t.removeRow(1), ['', '']);
      expect(t.rows, [
        ['b', ''],
        ['d', ''],
      ]);
      final one = TableBlock(
        rows: [
          ['only'],
        ],
      );
      expect(one.removeRow(0), isNull);
      expect(one.removeColumn(0), isNull);
    });

    test('an empty table is blank; its text shows in the preview', () {
      expect(Note(id: 'n', blocks: [TableBlock.empty()]).isBlank, isTrue);
      final note = Note(
        id: 'n',
        title: 'Shopping',
        blocks: [
          TableBlock(
            rows: [
              ['Item', 'Qty'],
              ['Milk', ''],
            ],
          ),
        ],
      );
      expect(note.isBlank, isFalse);
      expect(note.preview, 'Item · Qty | Milk');
    });
  });

  group('table blocks in a note', () {
    late MemoryNoteStore store;
    late Note note;

    setUp(() {
      store = MemoryNoteStore();
      note = Note(
        id: 'n1',
        title: 'Plan',
        blocks: [TextBlock(text: 'one')],
      );
    });

    Future<void> openNote(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: NoteScreen(store: store, note: note),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a new table has a header and two rows, with the cursor in '
        'the first cell', (tester) async {
      await openNote(tester);
      await tester.tap(find.byKey(const Key('add-table-block')));
      await tester.pumpAndSettle();
      expect(cells(), findsNWidgets(9));
      expect(cellHasFocus(tester, 0), isTrue);
      expect(find.byKey(rowTab), findsOneWidget);
      expect(find.byKey(columnTab), findsOneWidget);
      expect(find.byTooltip('Delete block'), findsOneWidget);
    });

    testWidgets('Next moves cell by cell and adds a row at the end', (
      tester,
    ) async {
      await openNote(tester);
      await tester.tap(find.byKey(const Key('add-table-block')));
      await tester.pumpAndSettle();
      for (final text in ['Item', 'Qty', 'Price', 'Milk', '1 l', '15k']) {
        final focused = [
          for (var i = 0; i < cells().evaluate().length; i++)
            if (cellHasFocus(tester, i)) i,
        ].single;
        await tester.enterText(cells().at(focused), text);
        await tester.testTextInput.receiveAction(TextInputAction.next);
        await tester.pumpAndSettle();
      }
      // Six cells filled; the third row's first cell has focus.
      expect(cellHasFocus(tester, 6), isTrue);
      for (final text in ['Eggs', '10', '28k']) {
        await tester.enterText(
          cells().at(
            [
              for (var i = 0; i < cells().evaluate().length; i++)
                if (cellHasFocus(tester, i)) i,
            ].single,
          ),
          text,
        );
        await tester.testTextInput.receiveAction(TextInputAction.next);
        await tester.pumpAndSettle();
      }
      // Next on the last cell added a fourth row.
      expect(cells(), findsNWidgets(12));
      expect(cellHasFocus(tester, 9), isTrue);

      await waitForSave(tester);
      expect(savedBlock(store, 'n1', 1), {
        'type': 'table',
        'header': true,
        'rows': [
          ['Item', 'Qty', 'Price'],
          ['Milk', '1 l', '15k'],
          ['Eggs', '10', '28k'],
          ['', '', ''],
        ],
      });
    });

    group('the row and column tabs', () {
      setUp(() {
        note.blocks.add(
          TableBlock(
            rows: [
              ['Item', 'Qty'],
              ['Milk', '1 l'],
            ],
            header: true,
          ),
        );
      });

      Future<void> editCell(WidgetTester tester, int index) async {
        await openNote(tester);
        await tester.tap(cells().at(index));
        await tester.pumpAndSettle();
      }

      testWidgets('show only while a cell is edited', (tester) async {
        await openNote(tester);
        expect(find.byKey(rowTab), findsNothing);
        expect(find.byKey(const Key('table-add-row')), findsNothing);
        await tester.tap(cells().at(0));
        await tester.pumpAndSettle();
        expect(find.byKey(rowTab), findsOneWidget);
        expect(find.byKey(columnTab), findsOneWidget);
        expect(find.byKey(const Key('table-add-row')), findsOneWidget);
        final first = tester.getCenter(find.byKey(rowTab));
        // Moving to another cell moves them.
        await tester.tap(cells().at(3));
        await tester.pumpAndSettle();
        expect(find.byKey(rowTab), findsOneWidget);
        expect(tester.getCenter(find.byKey(rowTab)).dy, greaterThan(first.dy));
        await tester.tap(find.byTooltip('Done'));
        await tester.pumpAndSettle();
        expect(find.byKey(rowTab), findsNothing);
        expect(find.byKey(columnTab), findsNothing);
      });

      testWidgets("a tab's menu names its row or column and keeps the "
          'cursor in the cell', (tester) async {
        await editCell(tester, 3);
        await tester.tap(find.byKey(rowTab));
        await tester.pumpAndSettle();
        expect(find.text('Row “Milk”'), findsOneWidget);
        expect(cellHasFocus(tester, 3), isTrue);
        // Tapping the tab again closes it.
        await tester.tap(find.byKey(rowTab));
        await tester.pumpAndSettle();
        expect(find.text('Row “Milk”'), findsNothing);
        await tester.tap(find.byKey(columnTab));
        await tester.pumpAndSettle();
        expect(find.text('Column “Qty”'), findsOneWidget);
        expect(cellHasFocus(tester, 3), isTrue);
      });

      testWidgets('adds a row below and a column to the right', (tester) async {
        await editCell(tester, 0);
        await useTab(tester, rowTab, const Key('table-add-row-below'));
        // The new row's first cell has the cursor.
        expect(cells(), findsNWidgets(6));
        expect(cellHasFocus(tester, 2), isTrue);
        await tester.enterText(cells().at(2), 'Eggs');
        await tester.pumpAndSettle();

        await useTab(tester, columnTab, const Key('table-add-column-right'));
        expect(cells(), findsNWidgets(9));
        expect(cellHasFocus(tester, 4), isTrue);
        await waitForSave(tester);
        expect(savedBlock(store, 'n1', 1)['rows'], [
          ['Item', '', 'Qty'],
          ['Eggs', '', ''],
          ['Milk', '', '1 l'],
        ]);
      });

      testWidgets('undo fits a column back after a row was added', (
        tester,
      ) async {
        await editCell(tester, 1);
        await useTab(tester, columnTab, const Key('table-delete-column'));
        // Next on the last cell adds a row while the Undo bar shows.
        await tester.tap(cells().at(1));
        await tester.pumpAndSettle();
        await tester.testTextInput.receiveAction(TextInputAction.next);
        await tester.pumpAndSettle();
        expect(cells(), findsNWidgets(3));

        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(cells(), findsNWidgets(6));
        expect(cellText(tester, 1), 'Qty');
        expect(cellText(tester, 3), '1 l');
        expect(cellText(tester, 5), '');
        await waitForSave(tester);
        expect(savedBlock(store, 'n1', 1)['rows'], [
          ['Item', 'Qty'],
          ['Milk', '1 l'],
          ['', ''],
        ]);
      });

      testWidgets('undo fits a row back after a column was deleted', (
        tester,
      ) async {
        await editCell(tester, 3);
        await useTab(tester, rowTab, const Key('table-delete-row'));
        final table = note.blocks[1] as TableBlock;
        // Changed behind the bar's back, as a later edit could.
        table.removeColumn(1);
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(table.rows, [
          ['Item'],
          ['Milk'],
        ]);
      });

      testWidgets('deletes a row and a column, with undo', (tester) async {
        await editCell(tester, 3);
        await useTab(tester, rowTab, const Key('table-delete-row'));
        expect(cells(), findsNWidgets(2));
        expect(find.text('Row deleted'), findsOneWidget);
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(cellText(tester, 2), 'Milk');
        expect(cellText(tester, 3), '1 l');

        await tester.tap(cells().at(1));
        await tester.pumpAndSettle();
        await useTab(tester, columnTab, const Key('table-delete-column'));
        expect(cells(), findsNWidgets(2));
        // The last column can't go.
        await tester.tap(find.byKey(columnTab));
        await tester.pumpAndSettle();
        final button = tester.widget<MenuItemButton>(
          find.byKey(const Key('table-delete-column')),
        );
        expect(button.onPressed, isNull);
        await waitForSave(tester);
        expect(savedBlock(store, 'n1', 1)['rows'], [
          ['Item'],
          ['Milk'],
        ]);
      });

      testWidgets('turns the header off and on', (tester) async {
        await editCell(tester, 3);
        // Only the first row's menu has it.
        await tester.tap(find.byKey(rowTab));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('table-header')), findsNothing);
        await tester.tap(cells().at(0));
        await tester.pumpAndSettle();
        await useTab(tester, rowTab, const Key('table-header'));
        await waitForSave(tester);
        expect(savedBlock(store, 'n1', 1).containsKey('header'), isFalse);
        await useTab(tester, rowTab, const Key('table-header'));
        await waitForSave(tester);
        expect(savedBlock(store, 'n1', 1)['header'], isTrue);
      });

      testWidgets('adds a row above and a column to the left', (tester) async {
        await editCell(tester, 3);
        await useTab(tester, rowTab, const Key('table-add-row-above'));
        // The new row's first cell has the cursor.
        expect(cellHasFocus(tester, 2), isTrue);
        await tester.tap(cells().at(5));
        await tester.pumpAndSettle();
        await useTab(tester, columnTab, const Key('table-add-column-left'));
        expect(cellHasFocus(tester, 7), isTrue);
        await waitForSave(tester);
        expect(savedBlock(store, 'n1', 1)['rows'], [
          ['Item', '', 'Qty'],
          ['', '', ''],
          ['Milk', '', '1 l'],
        ]);
      });

      testWidgets('moves rows and columns, keeping the cursor in the cell', (
        tester,
      ) async {
        await editCell(tester, 3);
        await tester.enterText(cells().at(3), '2 l');
        await useTab(tester, rowTab, const Key('table-move-row-up'));
        await useTab(tester, columnTab, const Key('table-move-column-left'));
        expect(cellHasFocus(tester, 0), isTrue);
        expect(cellText(tester, 0), '2 l');
        // Already first: no further.
        await tester.tap(find.byKey(rowTab));
        await tester.pumpAndSettle();
        final up = tester.widget<FilledButton>(
          find.byKey(const Key('table-move-row-up')),
        );
        expect(up.onPressed, isNull);
        await waitForSave(tester);
        expect(savedBlock(store, 'n1', 1)['rows'], [
          ['2 l', 'Milk'],
          ['Qty', 'Item'],
        ]);
        await tester.tap(find.byKey(const Key('table-move-row-down')));
        await tester.pumpAndSettle();
        await waitForSave(tester);
        expect(savedBlock(store, 'n1', 1)['rows'], [
          ['Qty', 'Item'],
          ['2 l', 'Milk'],
        ]);
      });

      testWidgets('the dashed buttons add a row and a column at the end', (
        tester,
      ) async {
        await editCell(tester, 0);
        await tester.tap(find.byKey(const Key('table-add-row')));
        await tester.pumpAndSettle();
        expect(cellHasFocus(tester, 4), isTrue);
        await tester.tap(find.byKey(const Key('table-add-column')));
        await tester.pumpAndSettle();
        // The new row's new last cell.
        expect(cellHasFocus(tester, 8), isTrue);
        await waitForSave(tester);
        expect(savedBlock(store, 'n1', 1)['rows'], [
          ['Item', 'Qty', ''],
          ['Milk', '1 l', ''],
          ['', '', ''],
        ]);
      });
    });

    testWidgets('a cell keeps its text when rows are added above it', (
      tester,
    ) async {
      note.blocks.add(
        TableBlock(
          rows: [
            ['a'],
            ['b'],
          ],
        ),
      );
      await openNote(tester);
      await tester.tap(cells().at(0));
      await tester.pumpAndSettle();
      await useTab(tester, rowTab, const Key('table-add-row-below'));
      // Typing in "b", now the third row, changes the right cell.
      await tester.enterText(cells().at(2), 'b2');
      await waitForSave(tester);
      expect(savedBlock(store, 'n1', 1)['rows'], [
        ['a'],
        [''],
        ['b2'],
      ]);
    });

    testWidgets('a table wider than the note scrolls sideways', (tester) async {
      note.blocks.add(
        TableBlock(
          rows: [
            [for (var i = 0; i < 6; i++) 'A fairly long heading $i'],
          ],
        ),
      );
      await openNote(tester);
      final scroll = tester.widget<SingleChildScrollView>(
        find.byKey(const Key('table-scroll')),
      );
      expect(scroll.controller!.position.maxScrollExtent, greaterThan(0));
      // Columns stop growing at the maximum width.
      final grid = tester.getSize(find.byKey(const Key('table-grid')));
      expect(grid.width, 6 * TableBlockEditor.maxColumnWidth);
      expect(find.byType(ShaderMask), findsOneWidget);
    });

    testWidgets('a narrow table fills the width of the note', (tester) async {
      note.blocks.add(TableBlock.empty());
      await openNote(tester);
      final surface = tester.getSize(
        find.ancestor(
          of: find.byKey(const Key('table-grid')),
          matching: find.byKey(const Key('block-surface')),
        ),
      );
      final grid = tester.getSize(find.byKey(const Key('table-grid')));
      expect(grid.width, surface.width - 2 * TableBlockEditor.margin);
      expect(find.byType(ShaderMask), findsNothing);
    });

    testWidgets('a column grows and shrinks with its text', (tester) async {
      note.blocks.add(
        TableBlock(
          rows: [
            ['a', 'b'],
          ],
        ),
      );
      await openNote(tester);
      double width(int column) => tester.getSize(cells().at(column)).width;
      expect(width(0), width(1));
      await tester.enterText(cells().at(0), 'A much longer piece of text');
      await tester.pump();
      expect(width(0), greaterThan(width(1)));
      await tester.enterText(cells().at(0), 'a');
      await tester.pump();
      expect(width(0), width(1));
    });
  });
}
