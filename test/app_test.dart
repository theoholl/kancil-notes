import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/main.dart';
import 'package:kancil/models/block.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/screens/note_screen.dart';
import 'package:kancil/storage/note_store.dart';
import 'package:material_ui/material_ui.dart';

Finder blockFields() => find.descendant(
  of: find.byType(ReorderableListView),
  matching: find.byWidgetPredicate(
    (w) => w is TextField && w.key != const Key('note-title'),
  ),
);

List<String> savedTexts(MemoryNoteStore store, String id) {
  final json = jsonDecode(store.files[id]!) as Map<String, dynamic>;
  return [for (final b in json['blocks'] as List) b['text'] as String];
}

Future<void> waitForSave(WidgetTester tester) async {
  await tester.pump(NoteScreen.saveDelay + const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

Future<void> openMenuAction(
  WidgetTester tester,
  int blockIndex,
  String label,
) async {
  await tester.tap(find.byTooltip('Block options').at(blockIndex));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the empty state', (tester) async {
    await tester.pumpWidget(KancilApp(store: MemoryNoteStore()));
    await tester.pumpAndSettle();
    expect(find.text('No notes yet'), findsOneWidget);
  });

  testWidgets('creates a note, adds blocks and saves it', (tester) async {
    final store = MemoryNoteStore();
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.text('New note'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('note-title')), 'Groceries');
    await tester.enterText(blockFields().first, 'Things for the weekend.');
    await tester.tap(find.byKey(const Key('add-text-block')));
    await tester.pumpAndSettle();
    expect(blockFields(), findsNWidgets(2));
    await tester.enterText(blockFields().at(1), 'Milk and bread');
    await waitForSave(tester);

    expect(store.files.length, 1);
    final id = store.files.keys.single;
    expect(savedTexts(store, id), [
      'Things for the weekend.',
      'Milk and bread',
    ]);

    // Back to the list: the note is there.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Groceries'), findsOneWidget);
    expect(find.text('Things for the weekend. Milk and bread'), findsOneWidget);
  });

  testWidgets('a text block holds several paragraphs', (tester) async {
    final store = MemoryNoteStore();
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New note'));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(blockFields().first);
    expect(field.maxLines, isNull, reason: 'the block grows with its text');
    expect(field.keyboardType, TextInputType.multiline);

    await tester.enterText(
      blockFields().first,
      'First paragraph.\n\nSecond paragraph.',
    );
    await waitForSave(tester);
    expect(blockFields(), findsOneWidget);
    expect(savedTexts(store, store.files.keys.single), [
      'First paragraph.\n\nSecond paragraph.',
    ]);
  });

  testWidgets('does not keep a new note left empty', (tester) async {
    final store = MemoryNoteStore();
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New note'));
    await tester.pumpAndSettle();
    await tester.enterText(blockFields().first, 'x');
    await waitForSave(tester);
    expect(store.files, hasLength(1));
    await tester.enterText(blockFields().first, '');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(store.files, isEmpty);
    expect(find.text('No notes yet'), findsOneWidget);
  });

  group('existing note', () {
    late MemoryNoteStore store;

    setUp(() async {
      store = MemoryNoteStore();
      await store.save(
        Note(
          id: 'n1',
          title: 'Plan',
          blocks: [
            TextBlock(text: 'one'),
            TextBlock(text: 'two'),
            TextBlock(text: 'three'),
          ],
        ),
      );
    });

    Future<void> openNote(WidgetTester tester) async {
      await tester.pumpWidget(KancilApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Plan'));
      await tester.pumpAndSettle();
    }

    testWidgets('opens and shows its blocks', (tester) async {
      await openNote(tester);
      expect(find.text('one'), findsOneWidget);
      expect(find.text('two'), findsOneWidget);
      expect(find.text('three'), findsOneWidget);
    });

    testWidgets('moves blocks with the menu', (tester) async {
      await openNote(tester);
      await openMenuAction(tester, 0, 'Move down');
      await waitForSave(tester);
      expect(savedTexts(store, 'n1'), ['two', 'one', 'three']);

      await openMenuAction(tester, 2, 'Move up');
      await waitForSave(tester);
      expect(savedTexts(store, 'n1'), ['two', 'three', 'one']);
    });

    testWidgets('reorders blocks by dragging the handle', (tester) async {
      await openNote(tester);
      final handle = find.byIcon(Icons.drag_indicator).first;
      final drag = await tester.startGesture(tester.getCenter(handle));
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 0; i < 10; i++) {
        await drag.moveBy(const Offset(0, 20));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await drag.up();
      await tester.pumpAndSettle();
      await waitForSave(tester);
      expect(savedTexts(store, 'n1').first, isNot('one'));
      expect(savedTexts(store, 'n1').toSet(), {'one', 'two', 'three'});
    });

    testWidgets('deletes a block and undoes it', (tester) async {
      await openNote(tester);
      await openMenuAction(tester, 1, 'Delete block');
      expect(find.text('two'), findsNothing);
      await waitForSave(tester);
      expect(savedTexts(store, 'n1'), ['one', 'three']);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      await waitForSave(tester);
      expect(savedTexts(store, 'n1'), ['one', 'two', 'three']);
    });

    testWidgets('deletes the note after confirming', (tester) async {
      await openNote(tester);
      await tester.tap(find.byTooltip('Delete note'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(store.files, isEmpty);
      expect(find.text('No notes yet'), findsOneWidget);
    });
  });
}
