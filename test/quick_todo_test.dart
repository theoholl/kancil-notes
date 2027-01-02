// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/backup/backup.dart';
import 'package:kancil/backup/zip.dart';
import 'package:kancil/editing/note_editor.dart';
import 'package:kancil/editing/quick_todo.dart';
import 'package:kancil/main.dart';
import 'package:kancil/models/block.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/storage/note_store.dart';
import 'package:kancil/widgets/quick_todo_card.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backup_platform.dart';
import 'support/memory_note_store.dart';
import 'support/memory_zip.dart';

/// A store whose reads of every note wait while [gate] is set, as a slow
/// phone's would.
class SlowStore extends MemoryNoteStore {
  Completer<void>? gate;

  @override
  Future<List<Note>> listNotes() async {
    await gate?.future;
    return super.listNotes();
  }
}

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

/// The checkbox that ticks the task with [text].
Finder checkboxOf(String text) => find.descendant(
  of: find.ancestor(of: find.text(text), matching: find.byType(Row)).first,
  matching: find.byType(Checkbox),
);

/// A task field with no text, other than the line that adds a task.
final blankTask = find.byWidgetPredicate(
  (w) =>
      w is TextField &&
      w.key != const Key('quick-todo-add') &&
      w.controller!.text.isEmpty,
);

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

  testWidgets('a task can be edited in place', (tester) async {
    final store = storeWithTodo([('Water plants', false)]);
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Water plants'));
    await tester.pump();
    final field = find.widgetWithText(TextField, 'Water plants');
    expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
    // Tapping the text edits it; it does not tick the task.
    expect(find.text('1 left'), findsOneWidget);
    await tester.enterText(field, 'Water the plants');
    await waitForSave(tester);
    expect(savedTasks(store), [('Water the plants', false)]);
  });

  testWidgets('Enter in a task adds one below, as in a note', (tester) async {
    final store = storeWithTodo([('Water plants', false), ('Feed cat', false)]);
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Water plants'));
    await tester.pump();
    final field = tester.widget<TextField>(
      find.widgetWithText(TextField, 'Water plants'),
    );
    field.controller!.selection = const TextSelection.collapsed(offset: 12);
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    // A blank task right below, with the cursor.
    final blank = blankTask;
    expect(blank, findsOneWidget);
    expect(tester.widget<TextField>(blank).focusNode!.hasFocus, isTrue);
    await tester.enterText(blank, 'Sweep');
    await waitForSave(tester);
    expect(savedTasks(store), [
      ('Water plants', false),
      ('Sweep', false),
      ('Feed cat', false),
    ]);
  });

  testWidgets('a task left blank goes', (tester) async {
    final store = storeWithTodo([('Water plants', false)]);
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Water plants'));
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    expect(blankTask, findsOneWidget);

    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pumpAndSettle();
    expect(blankTask, findsNothing);
    expect(find.text('Task deleted'), findsNothing);
    await waitForSave(tester);
    expect(savedTasks(store), [('Water plants', false)]);
  });

  testWidgets('a long task wraps, with its checkbox by the first line', (
    tester,
  ) async {
    const long =
        'Ask Pak Darto about the gutter, the loose roof tile over the '
        'kitchen, and whether the rain barrel can move to the back';
    await tester.pumpWidget(KancilApp(store: storeWithTodo([(long, false)])));
    await tester.pumpAndSettle();
    final text = tester.getRect(find.text(long));
    final box = tester.getRect(checkboxOf(long));
    expect(text.height, greaterThan(48));
    expect(box.top, lessThanOrEqualTo(text.top + 4));
  });

  testWidgets('a long new task wraps in the add line', (tester) async {
    await tester.pumpWidget(KancilApp(store: MemoryNoteStore()));
    await tester.pumpAndSettle();
    final add = find.byKey(const Key('quick-todo-add'));
    final before = tester.getSize(add).height;
    await tester.enterText(add, 'A rather long task ' * 6);
    await tester.pump();
    expect(tester.getSize(add).height, greaterThan(before));
  });

  testWidgets('grabbing the grip drags the task to a new place', (
    tester,
  ) async {
    final store = storeWithTodo([
      ('Water plants', false),
      ('Feed cat', false),
      ('Call Ibu', false),
    ]);
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();
    final drag = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('item-grip')).first),
    );
    await tester.pump(const Duration(milliseconds: 200));
    for (var i = 0; i < 10; i++) {
      await drag.moveBy(const Offset(0, 12));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await drag.up();
    await tester.pumpAndSettle();
    await waitForSave(tester);
    final tasks = savedTasks(store);
    expect(tasks.first.$1, isNot('Water plants'));
    expect(tasks.map((t) => t.$1).toSet(), {
      'Water plants',
      'Feed cat',
      'Call Ibu',
    });
    expect(tasks.every((t) => !t.$2), isTrue, reason: 'dragging must not tick');
  });

  testWidgets('a swiped task stays inside the card', (tester) async {
    await tester.pumpWidget(
      KancilApp(store: storeWithTodo([('Water plants', false)])),
    );
    await tester.pumpAndSettle();
    expect(
      find.ancestor(
        of: find.byType(Dismissible),
        matching: find.byType(ClipRRect),
      ),
      findsWidgets,
    );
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

    await tester.tap(checkboxOf('Water plants'));
    await tester.pump();
    // Still there, struck through, for a moment.
    expect(find.text('Water plants'), findsOneWidget);
    expect(find.text('1 left'), findsOneWidget);
    await tester.pump(QuickTodoCard.linger + QuickTodoCard.fade);
    await tester.pumpAndSettle();
    expect(find.text('Water plants'), findsNothing);

    // Changed your mind: tick it off again before it goes, and it stays.
    await tester.tap(checkboxOf('Feed cat'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(checkboxOf('Feed cat'));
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
      tester.getSemantics(checkboxOf('Water plants')),
      matchesSemantics(
        label: 'Water plants',
        customActions: const [CustomSemanticsAction(label: 'Delete task')],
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

  testWidgets('Clear leaves a task ticked a moment ago', (tester) async {
    final store = storeWithTodo([('Water plants', false), ('Post card', true)]);
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Show 1 done'));
    await tester.pumpAndSettle();
    // Still in the open list for a moment, not under the done ones.
    await tester.tap(checkboxOf('Water plants'));
    await tester.pump();
    await tester.tap(find.text('Clear'));
    await tester.pump();
    expect(find.text('1 task cleared'), findsOneWidget);
    expect(find.text('Water plants'), findsOneWidget);
    await tester.pump(QuickTodoCard.linger + QuickTodoCard.fade);
    await waitForSave(tester);
    expect(savedTasks(store), [('Water plants', true)]);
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
    await tester.tap(checkboxOf('Post card'));
    await tester.pumpAndSettle();
    expect(find.text('Post card'), findsOneWidget);
    expect(find.text('2 left'), findsOneWidget);
    expect(find.text('Hide done'), findsNothing);
    await waitForSave(tester);
    expect(savedTasks(store), [('Water plants', false), ('Post card', false)]);

    // Hidden again with the button.
    await tester.tap(checkboxOf('Water plants'));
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

  group('tasks added while the list is read again stay', () {
    test('when the saved list is the same note', () async {
      final store = storeWithTodo([('Water plants', false)]);
      final todo = QuickTodo(store: store);
      todo.load(await store.load('todo'));
      await todo.flush();
      todo.add('Call Ibu');
      // Read again, as after a restore, before the new task was saved.
      todo.load(await store.load('todo'));
      expect(todo.note!.id, 'todo');
      expect(
        [for (final t in todo.tasks) t.text],
        ['Water plants', 'Call Ibu'],
      );
      await todo.flush();
      expect(savedTasks(store), [('Water plants', false), ('Call Ibu', false)]);
      todo.dispose();
    });

    test('when the saved list is another note', () async {
      final store = MemoryNoteStore();
      final todo = QuickTodo(store: store);
      todo.load(null);
      todo.add('Call Ibu');
      await todo.flush();
      final made = todo.note!.id;
      // A restore brings a list of its own.
      final restored = storeWithTodo([('Buy rice', true)]);
      store.files['todo'] = restored.files['todo']!;
      todo.load(await store.load('todo'));
      await todo.flush();
      await pumpEventQueue();
      expect(todo.note!.id, 'todo');
      expect(store.files.containsKey(made), isFalse);
      expect(savedTasks(store), [('Buy rice', true), ('Call Ibu', false)]);
      todo.dispose();
    });

    test('when nothing is saved yet', () async {
      final store = MemoryNoteStore();
      final todo = QuickTodo(store: store);
      todo.add('Call Ibu');
      todo.load(null);
      expect([for (final t in todo.tasks) t.text], ['Call Ibu']);
      todo.dispose();
    });

    test('but a list read again keeps no task twice', () async {
      final store = storeWithTodo([('Water plants', false)]);
      final todo = QuickTodo(store: store);
      todo.load(await store.load('todo'));
      todo.load(await store.load('todo'));
      expect([for (final t in todo.tasks) t.text], ['Water plants']);
      todo.dispose();
    });

    testWidgets('in a restore of a file Kancil was opened with', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final store = SlowStore()
        ..files.addAll(storeWithTodo([('Water plants', false)]).files);
      final sink = MemoryZipSink();
      await writeBackup(storeWithTodo([('Buy rice', false)]), ZipWriter(sink));
      final platform = FakeBackupPlatform();
      await tester.pumpWidget(KancilApp(store: store, backup: platform));
      await tester.pumpAndSettle();

      platform.openWith(sink.bytes, name: 'backup.kancil');
      await tester.pumpAndSettle();
      expect(find.text('Restore this backup?'), findsOneWidget);
      // The restore reads the notes slowly; a task is added meanwhile.
      final gate = store.gate = Completer<void>();
      await tester.tap(find.widgetWithText(FilledButton, 'Restore'));
      await tester.pumpAndSettle();
      await addTask(tester, 'Call Ibu');
      store.gate = null;
      gate.complete();
      await tester.pumpAndSettle();
      await waitForSave(tester);

      for (final text in ['Water plants', 'Buy rice', 'Call Ibu']) {
        expect(find.text(text), findsOneWidget);
      }
      expect(savedTasks(store), [
        ('Water plants', false),
        ('Buy rice', false),
        ('Call Ibu', false),
      ]);
    });
  });
}
