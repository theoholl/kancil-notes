import 'dart:convert';

import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/editing/note_editor.dart';
import 'package:kancil/main.dart';
import 'package:kancil/models/block.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/storage/note_store.dart';
import 'package:kancil/widgets/quick_todo_card.dart';
import 'package:material_ui/material_ui.dart';

import 'support/memory_note_store.dart';

/// The saved to-do note's tasks, as text and whether each is ticked.
List<(String, bool)> savedTasks(MemoryNoteStore store) {
  final source = store.files.values.singleWhere(
    (s) => (jsonDecode(s) as Map)['pinned'] == 'todo',
  );
  final json = jsonDecode(source) as Map<String, dynamic>;
  final list = (json['blocks'] as List).first as Map<String, dynamic>;
  return [
    for (final i in list['items'] as List)
      if ((i['text'] as String).isNotEmpty)
        (i['text'] as String, i['checked'] as bool),
  ];
}

Future<void> waitForSave(WidgetTester tester) async {
  await tester.pump(NoteEditor.saveDelay + const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

Future<void> addTask(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const Key('quick-todo-add')), text);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pump();
}

MemoryNoteStore storeWithTodo(List<(String, bool)> tasks, {String? other}) {
  final store = MemoryNoteStore();
  store.files['todo'] = encodeNote(
    Note(
      id: 'todo',
      title: 'To do',
      pinned: Note.todoPin,
      created: DateTime(2026, 12, 1),
      blocks: [
        ChecklistBlock(
          items: [
            for (final (text, checked) in tasks)
              ChecklistItem(text: text, checked: checked),
          ],
        ),
      ],
    ),
  );
  if (other != null) {
    store.files['other'] = encodeNote(
      Note(
        id: 'other',
        title: other,
        blocks: [TextBlock(text: 'Some text')],
        created: DateTime(2026, 12, 20),
      ),
    );
  }
  return store;
}

void main() {
  test('a pinned note keeps its pin in its file', () {
    final note = Note.quickTodo();
    final json = note.toJson();
    expect(json['pinned'], 'todo');
    final again = Note.fromJson(
      note.id,
      jsonDecode(jsonEncode(json)) as Map<String, dynamic>,
    );
    expect(again.isQuickTodo, isTrue);
    expect(again.extra.containsKey('pinned'), isFalse);
    expect(Note.empty().toJson().containsKey('pinned'), isFalse);
  });

  testWidgets('adds a task on an empty home screen', (tester) async {
    final store = MemoryNoteStore();
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('No notes yet'), findsOneWidget);
    expect(find.text('Add a task'), findsOneWidget);

    await addTask(tester, 'Buy sambal');
    await addTask(tester, 'Call Ibu');
    await waitForSave(tester);

    expect(find.text('Buy sambal'), findsOneWidget);
    expect(find.text('2 left'), findsOneWidget);
    // The field stays ready for the next task.
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('quick-todo-add')))
          .controller!
          .text,
      isEmpty,
    );
    expect(savedTasks(store), [('Buy sambal', false), ('Call Ibu', false)]);
    // The to-do list is not one of the notes.
    expect(find.text('No notes yet'), findsOneWidget);
  });

  testWidgets('is not counted or listed as a note', (tester) async {
    await tester.pumpWidget(
      KancilApp(store: storeWithTodo([('Water plants', false)], other: 'Trip')),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 note · 1 to do'), findsOneWidget);
    // The notes have their own heading under the greeting.
    expect(find.text('Notes'), findsOneWidget);
    expect(find.text('Water plants'), findsOneWidget);
    expect(find.text('Trip'), findsOneWidget);
    expect(find.text('1 left'), findsOneWidget);
  });

  testWidgets('a ticked task goes after a moment, unless ticked off again', (
    tester,
  ) async {
    final store = storeWithTodo([
      ('Water plants', false),
      ('Feed cat', false),
      ('Post card', true),
    ]);
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();
    // Ticked tasks are not shown.
    expect(find.text('Post card'), findsNothing);
    expect(find.text('Show 1 done'), findsOneWidget);

    await tester.tap(find.text('Water plants'));
    await tester.pump();
    // Still there, struck through, for a moment.
    expect(find.text('Water plants'), findsOneWidget);
    expect(find.text('1 left'), findsOneWidget);
    await tester.pump(QuickTodoCard.linger + QuickTodoCard.fade);
    await tester.pumpAndSettle();
    expect(find.text('Water plants'), findsNothing);

    // Changed your mind: tick it off again before it goes, and it stays.
    await tester.tap(find.text('Feed cat'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Feed cat'));
    await tester.pump(QuickTodoCard.linger + QuickTodoCard.fade);
    await tester.pumpAndSettle();
    expect(find.text('Feed cat'), findsOneWidget);
    await waitForSave(tester);
    expect(savedTasks(store), [
      ('Water plants', true),
      ('Feed cat', false),
      ('Post card', true),
    ]);
  });

  testWidgets('swiping a task deletes it, with undo', (tester) async {
    final store = storeWithTodo([('Water plants', false), ('Feed cat', false)]);
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();

    await tester.drag(find.text('Water plants'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('Water plants'), findsNothing);
    expect(find.text('Task deleted'), findsOneWidget);
    await waitForSave(tester);
    expect(savedTasks(store), [('Feed cat', false)]);

    await tester.tap(find.text('Undo'));
    await waitForSave(tester);
    expect(find.text('Water plants'), findsOneWidget);
    expect(savedTasks(store), [('Water plants', false), ('Feed cat', false)]);
  });

  testWidgets('each task is one labelled checkbox for screen readers', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final store = storeWithTodo([('Water plants', false)]);
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.text('Water plants')),
      matchesSemantics(
        label: 'Water plants',
        hasCheckedState: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    semantics.dispose();
  });

  testWidgets('a named action deletes a task, with undo', (tester) async {
    final semantics = tester.ensureSemantics();
    final store = storeWithTodo([('Water plants', false), ('Feed cat', false)]);
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();

    tester.semantics.customAction(
      find.semantics.byLabel('Water plants'),
      const CustomSemanticsAction(label: 'Delete task'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Water plants'), findsNothing);
    expect(find.text('Task deleted'), findsOneWidget);
    await waitForSave(tester);
    expect(savedTasks(store), [('Feed cat', false)]);

    await tester.tap(find.text('Undo'));
    await waitForSave(tester);
    expect(find.text('Water plants'), findsOneWidget);
    expect(savedTasks(store), [('Water plants', false), ('Feed cat', false)]);
    semantics.dispose();
  });

  testWidgets('with a screen reader the Undo bar stays until closed', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final store = storeWithTodo([('Water plants', false), ('Feed cat', false)]);
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();
    await tester.drag(find.text('Water plants'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('without a screen reader the Undo bar goes by itself', (
    tester,
  ) async {
    final store = storeWithTodo([('Water plants', false), ('Feed cat', false)]);
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();
    await tester.drag(find.text('Water plants'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('clears done tasks, with undo', (tester) async {
    final store = storeWithTodo([('Water plants', false), ('Post card', true)]);
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Show 1 done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('1 task cleared'), findsOneWidget);
    expect(find.text('Post card'), findsNothing);
    await waitForSave(tester);
    expect(savedTasks(store), [('Water plants', false)]);

    await tester.tap(find.text('Undo'));
    await waitForSave(tester);
    expect(savedTasks(store), [('Water plants', false), ('Post card', true)]);
  });

  testWidgets('shows the done tasks, and unticks one', (tester) async {
    final store = storeWithTodo([('Water plants', false), ('Post card', true)]);
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('Post card'), findsNothing);

    await tester.tap(find.text('Show 1 done'));
    await tester.pumpAndSettle();
    expect(find.text('Post card'), findsOneWidget);
    expect(find.text('Hide done'), findsOneWidget);

    // Unticked, it's a task to do again.
    await tester.tap(find.text('Post card'));
    await tester.pumpAndSettle();
    expect(find.text('Post card'), findsOneWidget);
    expect(find.text('2 left'), findsOneWidget);
    expect(find.text('Hide done'), findsNothing);
    await waitForSave(tester);
    expect(savedTasks(store), [('Water plants', false), ('Post card', false)]);

    // Hidden again with the button.
    await tester.tap(find.text('Water plants'));
    await tester.pump(QuickTodoCard.linger + QuickTodoCard.fade);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show 1 done'));
    await tester.pumpAndSettle();
    expect(find.text('Water plants'), findsOneWidget);
    await tester.tap(find.text('Hide done'));
    await tester.pumpAndSettle();
    expect(find.text('Water plants'), findsNothing);
  });

  testWidgets('folds up, and stays folded', (tester) async {
    final store = storeWithTodo([('Water plants', false)]);
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.text('To do'));
    await waitForSave(tester);
    expect(find.text('Water plants'), findsNothing);
    expect(find.text('1 left'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('Water plants'), findsNothing);
    expect(find.text('1 left'), findsOneWidget);
  });

  testWidgets('folds up when empty too, and stays folded', (tester) async {
    final store = MemoryNoteStore();
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quick-todo-add')), findsOneWidget);

    await tester.tap(find.text('To do'));
    await waitForSave(tester);
    expect(find.byKey(const Key('quick-todo-add')), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quick-todo-add')), findsNothing);
    // Still no notes, only the folded card.
    expect(find.text('No notes yet'), findsOneWidget);

    await tester.tap(find.text('To do'));
    await tester.pumpAndSettle();
    await addTask(tester, 'Water plants');
    await waitForSave(tester);
    expect(savedTasks(store), [('Water plants', false)]);
  });

  testWidgets('search finds the to-do list', (tester) async {
    final store = storeWithTodo([('Water plants', false)], other: 'Trip');
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Search notes'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('search-field')), 'plants');
    await tester.pumpAndSettle();
    expect(find.text('1 note'), findsOneWidget);
    expect(find.text('To do'), findsOneWidget);

    // It opens on the home screen, not as a note.
    await tester.tap(find.text('To do'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('search-field')), findsNothing);
    expect(find.text('Water plants'), findsOneWidget);
    expect(find.byKey(const Key('quick-todo-add')), findsOneWidget);
  });

  testWidgets('has no way to open it as a note', (tester) async {
    await tester.pumpWidget(
      KancilApp(store: storeWithTodo([('Water plants', false)])),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Open as a note'), findsNothing);
    expect(find.byIcon(Icons.open_in_full), findsNothing);
  });
}
