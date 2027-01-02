// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/main.dart';
import 'package:kancil/models/block.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/screens/note_screen.dart';
import 'package:kancil/screens/notes_list_screen.dart';
import 'package:kancil/widgets/blocks/block_kind.dart';
import 'package:kancil/widgets/dates.dart';
import 'package:kancil/mascot/wake_up_transition.dart';

import 'support/memory_note_store.dart';

import 'package:kancil/widgets/blocks/checklist_block_editor.dart';
import 'package:kancil/mascot/kancil_mascot.dart';
import 'package:kancil/widgets/blocks/text_block_editor.dart';
import 'package:kancil/widgets/blocks/styled_text_controller.dart';
import 'package:kancil/models/inline_styles.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kancil/editing/note_editor.dart';

/// The text fields of text blocks, in order.
Finder blockFields() => find.descendant(
  of: find.byType(TextBlockEditor),
  matching: find.byType(TextField),
);

List<String> savedTexts(MemoryNoteStore store, String id) {
  final json = jsonDecode(store.files[id]!) as Map<String, dynamic>;
  return [
    for (final b in json['blocks'] as List)
      if (b['type'] == 'text') b['text'] as String,
  ];
}

Future<void> waitForSave(WidgetTester tester) async {
  await tester.pump(NoteEditor.saveDelay + const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

/// Taps into block [blockIndex] to edit it, then taps a title bar action.
Future<void> blockAction(
  WidgetTester tester,
  int blockIndex,
  String tooltip,
) async {
  await tester.tap(blockFields().at(blockIndex));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip(tooltip));
  await tester.pumpAndSettle();
}

void main() {
  checklistTests();

  testWidgets('shows the empty state', (tester) async {
    await tester.pumpWidget(KancilApp(store: MemoryNoteStore()));
    await tester.pumpAndSettle();
    expect(find.text('No notes yet'), findsOneWidget);
    expect(
      tester.widget<KancilMascot>(find.byType(KancilMascot)).pose,
      KancilPose.resting,
    );
  });

  testWidgets('a note from a newer Kancil says its changes are not saved', (
    tester,
  ) async {
    final store = MemoryNoteStore();
    store.files['future'] =
        '{"version": ${Note.formatVersion + 1}, "title": "From the future",'
        ' "blocks": [{"type": "text", "text": "hi"}]}';
    final before = store.files['future'];
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('From the future'));
    await tester.pumpAndSettle();
    expect(find.textContaining('saved by a newer version'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('note-title')), 'Changed');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(store.files['future'], before);
  });

  group('back on the list', () {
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

    /// The titles of the note tiles, top to bottom.
    List<String> titles(WidgetTester tester) => [
      for (final t in tester.widgetList<ListTile>(
        // Not the note's menu, which may still be closing.
        find.descendant(
          of: find.byType(NotesListScreen),
          matching: find.byType(ListTile),
        ),
      ))
        ((t.title! as Text).data!),
    ];

    testWidgets('an edited note moves to the top as soon as you go back', (
      tester,
    ) async {
      await tester.pumpWidget(KancilApp(store: store));
      await tester.pumpAndSettle();
      expect(titles(tester), ['Newer', 'Older']);

      await tester.tap(find.text('Older'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('note-title')), 'Edited');
      await tester.pageBack();
      // One frame in, before the closing animation or the save finishes,
      // its place at the top is ready, and its old place is still there
      // too, to close as the note slides up.
      await tester.pump();
      expect(titles(tester), ['Edited', 'Newer', 'Edited']);

      await tester.pumpAndSettle();
      expect(titles(tester), ['Edited', 'Newer']);
    });

    testWidgets('a note you only looked at stays where it was', (tester) async {
      await tester.pumpWidget(KancilApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Older'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pump();
      expect(titles(tester), ['Newer', 'Older']);
      await tester.pumpAndSettle();
      expect(titles(tester), ['Newer', 'Older']);
    });

    /// Opens [title] and deletes it.
    Future<void> deleteNote(WidgetTester tester, String title) async {
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Note options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete note'));
    }

    /// Waits for the Undo bar to go by itself.
    Future<void> waitOutUndo(WidgetTester tester) async {
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    }

    testWidgets('a deleted note folds away, with an Undo bar', (tester) async {
      await tester.pumpWidget(KancilApp(store: store));
      await tester.pumpAndSettle();
      await deleteNote(tester, 'Older');
      // No question first: it goes right away.
      await tester.pump();
      expect(find.byType(AlertDialog), findsNothing);
      await tester.pumpAndSettle();
      expect(titles(tester), ['Newer']);
      expect(find.text('Note deleted'), findsOneWidget);
      expect(find.text('You have 1 note.'), findsOneWidget);
      // The file stays until the bar has gone.
      expect(store.files.containsKey('old'), isTrue);
      await waitOutUndo(tester);
      expect(find.text('Note deleted'), findsNothing);
      expect(store.files.containsKey('old'), isFalse);
      expect(titles(tester), ['Newer']);
    });

    testWidgets('Undo brings a deleted note back to its place', (tester) async {
      await tester.pumpWidget(KancilApp(store: store));
      await tester.pumpAndSettle();
      await deleteNote(tester, 'Newer');
      await tester.pumpAndSettle();
      expect(titles(tester), ['Older']);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(titles(tester), ['Newer', 'Older']);
      expect(find.text('You have 2 notes.'), findsOneWidget);
      await waitOutUndo(tester);
      expect(store.files.keys, containsAll(['old', 'new']));
      expect(titles(tester), ['Newer', 'Older']);
    });

    testWidgets('Undo works while Kancil is still carrying the note', (
      tester,
    ) async {
      await tester.pumpWidget(KancilApp(store: store));
      await tester.pumpAndSettle();
      await deleteNote(tester, 'Older');
      // Partway through: the note is folded up and Kancil has come for it.
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('Note deleted'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(titles(tester), ['Newer', 'Older']);
      await waitOutUndo(tester);
      expect(store.files.containsKey('old'), isTrue);
    });

    testWidgets('a deleted note keeps its pictures until the bar goes', (
      tester,
    ) async {
      store.images['images/x.jpg'] = Uint8List.fromList([1, 2, 3]);
      await store.save(
        Note(
          id: 'old',
          title: 'Older',
          blocks: [
            ImageBlock(images: [ImageItem(file: 'images/x.jpg')]),
          ],
          updated: DateTime(2026, 1, 1),
        ),
      );
      await tester.pumpWidget(KancilApp(store: store));
      await tester.pumpAndSettle();
      await deleteNote(tester, 'Older');
      await tester.pumpAndSettle();
      expect(store.images.keys, ['images/x.jpg']);
      await waitOutUndo(tester);
      expect(store.images, isEmpty);
    });

    testWidgets('deleting another note finishes the first deletion', (
      tester,
    ) async {
      await tester.pumpWidget(KancilApp(store: store));
      await tester.pumpAndSettle();
      await deleteNote(tester, 'Older');
      await tester.pumpAndSettle();
      await deleteNote(tester, 'Newer');
      await tester.pumpAndSettle();
      expect(store.files.containsKey('old'), isFalse);
      expect(store.files.containsKey('new'), isTrue);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(titles(tester), ['Newer']);
    });

    testWidgets('with reduced motion only the Undo bar shows', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpWidget(KancilApp(store: store));
      await tester.pumpAndSettle();
      await deleteNote(tester, 'Older');
      await tester.pump();
      await tester.pump();
      expect(titles(tester), ['Newer']);
      await tester.pumpAndSettle();
      expect(find.text('Note deleted'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pump();
      expect(titles(tester), ['Newer', 'Older']);
    });

    testWidgets('a new empty note that is deleted has no Undo', (tester) async {
      await tester.pumpWidget(KancilApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New note'));
      await tester.pumpAndSettle();
      // A new note starts with its first block being edited.
      await tester.tap(find.byTooltip('Done'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Note options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete note'));
      await tester.pumpAndSettle();
      expect(find.text('Note deleted'), findsNothing);
      expect(titles(tester), ['Newer', 'Older']);
      expect(store.files.length, 2);
    });

    testWidgets('Kancil wakes up for the first note', (tester) async {
      await tester.pumpWidget(KancilApp(store: MemoryNoteStore()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New note'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('note-title')), 'First');
      await tester.pageBack();
      // The welcome waits until the note screen has closed.
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      expect(find.text('No notes yet'), findsNothing);
      expect(find.byType(WakeUpTransition), findsNothing);
      expect(titles(tester), ['First']);
    });

    testWidgets('the welcome plays between the empty list and the notes', (
      tester,
    ) async {
      await tester.pumpWidget(KancilApp(store: MemoryNoteStore()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New note'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('note-title')), 'First');
      await tester.pageBack();
      // Let the closing animation and the save finish, but not the welcome.
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        if (find.byType(WakeUpTransition).evaluate().isNotEmpty) break;
      }
      expect(find.byType(WakeUpTransition), findsOneWidget);
      await tester.pump(WakeUpTransition.duration ~/ 2);
      // Mid-jump: Kancil is painted by the jump; both mascots are hidden.
      expect(find.byType(KancilMascot), findsNWidgets(2));
      for (final o in tester.widgetList<Opacity>(
        find.ancestor(
          of: find.byType(KancilMascot),
          matching: find.byType(Opacity),
        ),
      )) {
        if (o.child is KancilMascot) expect(o.opacity, 0);
      }
      await tester.pumpAndSettle();
      expect(find.byType(WakeUpTransition), findsNothing);
      expect(find.byType(KancilMascot), findsOneWidget);
      expect(titles(tester), ['First']);
    });

    testWidgets('a blank first note leaves Kancil resting', (tester) async {
      await tester.pumpWidget(KancilApp(store: MemoryNoteStore()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New note'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(WakeUpTransition), findsNothing);
      expect(find.text('No notes yet'), findsOneWidget);
    });
  });

  testWidgets('Kancil greets you above the notes', (tester) async {
    final store = MemoryNoteStore();
    await store.save(Note(id: 'n1', title: 'Groceries'));
    await tester.pumpWidget(KancilApp(store: store));
    await tester.pumpAndSettle();
    expect(find.byType(KancilMascot), findsOneWidget);
    expect(find.text('You have 1 note.'), findsOneWidget);
    expect(find.text('Groceries'), findsOneWidget);
  });

  test('greets by the time of day', () {
    expect(greetingFor(DateTime(2026, 1, 1, 4, 59)), 'Good evening');
    expect(greetingFor(DateTime(2026, 1, 1, 5)), 'Good morning');
    expect(greetingFor(DateTime(2026, 1, 1, 12)), 'Good afternoon');
    expect(greetingFor(DateTime(2026, 1, 1, 18)), 'Good evening');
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
    expect(
      tester
          .widget<EditableText>(
            find.descendant(
              of: blockFields().at(1),
              matching: find.byType(EditableText),
            ),
          )
          .focusNode
          .hasFocus,
      isTrue,
      reason: 'a new block gets the cursor',
    );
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

  testWidgets('a new note slides in live, with its cursor already there', (
    tester,
  ) async {
    await tester.pumpWidget(KancilApp(store: MemoryNoteStore()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New note'));
    // A few frames into the page transition.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final route = ModalRoute.of(tester.element(find.byType(NoteScreen)))!;
    expect(route.animation!.isAnimating, isTrue);
    expect(
      route.allowSnapshotting,
      isFalse,
      reason:
          'a still picture of the page would hide the focus until the '
          'page settles',
    );
    final field = find.descendant(
      of: blockFields().first,
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
    await tester.pumpAndSettle();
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

    group('switching apps', () {
      /// Moves the app to the background the way the system does.
      void goToBackground(WidgetTester tester) {
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
      }

      tearDown(() {
        TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
      });

      testWidgets('saves the last words right away', (tester) async {
        await openNote(tester);
        await tester.enterText(blockFields().at(1), 'two and more');
        await tester.pump();
        goToBackground(tester);
        // Well before the save delay is over.
        await tester.pump(const Duration(milliseconds: 1));
        expect(savedTexts(store, 'n1'), ['one', 'two and more', 'three']);
        await waitForSave(tester);
      });

      testWidgets('saves the title too', (tester) async {
        await openNote(tester);
        await tester.enterText(find.byKey(const Key('note-title')), 'Trip');
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump(const Duration(milliseconds: 1));
        final json = jsonDecode(store.files['n1']!) as Map<String, dynamic>;
        expect(json['title'], 'Trip');
        await waitForSave(tester);
      });

      testWidgets('does not rewrite a note without changes', (tester) async {
        await openNote(tester);
        final before = store.files['n1'];
        goToBackground(tester);
        await waitForSave(tester);
        expect(store.files['n1'], before);
      });

      testWidgets('stops listening once the note is closed', (tester) async {
        await openNote(tester);
        await tester.enterText(blockFields().at(0), 'changed');
        await tester.pageBack();
        await tester.pumpAndSettle();
        final before = store.files['n1'];
        goToBackground(tester);
        await tester.pumpAndSettle();
        expect(store.files['n1'], before);
        expect(savedTexts(store, 'n1').first, 'changed');
      });
    });

    testWidgets('shows block actions only while a block is edited', (
      tester,
    ) async {
      await openNote(tester);
      expect(find.byTooltip('Note options'), findsOneWidget);
      expect(find.byTooltip('Delete block'), findsNothing);

      await tester.tap(blockFields().at(1));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Note options'), findsNothing);
      expect(find.byTooltip('Move block up'), findsOneWidget);
      expect(find.byTooltip('Move block down'), findsOneWidget);
      expect(find.byTooltip('Delete block'), findsOneWidget);
      List<double> handleOpacities() => tester
          .widgetList<AnimatedOpacity>(
            find.ancestor(
              of: find.byIcon(Icons.drag_indicator),
              matching: find.byType(AnimatedOpacity),
            ),
          )
          .map((o) => o.opacity)
          .toList();
      expect(handleOpacities().take(2), [
        0,
        1,
      ], reason: 'only the edited block shows its handle');

      await tester.tap(find.byTooltip('Done'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Note options'), findsOneWidget);
      expect(find.byTooltip('Delete block'), findsNothing);
      expect(handleOpacities(), everyElement(0));
    });

    testWidgets('adds a block of the chosen type below the edited one', (
      tester,
    ) async {
      await openNote(tester);
      await tester.tap(blockFields().at(0));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add block below'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(PopupMenuItem<BlockKind>, 'Checklist'),
      );
      await tester.pumpAndSettle();

      // The new checklist sits between "one" and "two" and has the cursor.
      final list = find.byType(ChecklistBlockEditor);
      expect(list, findsOneWidget);
      expect(
        tester.getTopLeft(list).dy,
        allOf(
          greaterThan(tester.getTopLeft(find.text('one')).dy),
          lessThan(tester.getTopLeft(find.text('two')).dy),
        ),
      );
      final field = tester.widget<TextField>(checklistFields().first);
      expect(field.focusNode!.hasFocus, isTrue);
      expect(find.byTooltip('Delete block'), findsOneWidget);

      await tester.enterText(checklistFields().first, 'Milk');
      await waitForSave(tester);
      final json = jsonDecode(store.files['n1']!) as Map<String, dynamic>;
      expect(
        [for (final b in json['blocks'] as List) b['type']],
        ['text', 'checklist', 'text', 'text'],
      );

      // Then a text block below the checklist.
      await tester.tap(find.byTooltip('Add block below'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PopupMenuItem<BlockKind>, 'Text'));
      await tester.pumpAndSettle();
      await tester.enterText(blockFields().at(1), 'after the list');
      await waitForSave(tester);
      expect(savedTexts(store, 'n1').where((t) => t.isNotEmpty).toList(), [
        'one',
        'after the list',
        'two',
        'three',
      ]);
    });

    testWidgets('closing the add menu keeps the block active', (tester) async {
      await openNote(tester);
      await tester.tap(blockFields().at(0));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add block below'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 590));
      await tester.pumpAndSettle();
      expect(blockFields(), findsNWidgets(3));
      expect(find.byTooltip('Delete block'), findsOneWidget);
    });

    testWidgets('moves the edited block with the title bar', (tester) async {
      await openNote(tester);
      await blockAction(tester, 0, 'Move block down');
      await waitForSave(tester);
      expect(savedTexts(store, 'n1'), ['two', 'one', 'three']);

      // The block stays in edit mode, so it can move again.
      await tester.tap(find.byTooltip('Move block down'));
      await tester.pumpAndSettle();
      await waitForSave(tester);
      expect(savedTexts(store, 'n1'), ['two', 'three', 'one']);
      final last = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.arrow_downward),
      );
      expect(last.onPressed, isNull, reason: 'already at the bottom');

      await tester.tap(find.byTooltip('Move block up'));
      await tester.pumpAndSettle();
      await waitForSave(tester);
      expect(savedTexts(store, 'n1'), ['two', 'one', 'three']);
    });

    testWidgets('reorders blocks by dragging the handle', (tester) async {
      await openNote(tester);
      final handle = find.byKey(const Key('block-handle')).first;
      final drag = await tester.startGesture(tester.getCenter(handle));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      for (var i = 0; i < 10; i++) {
        await drag.moveBy(const Offset(0, 40));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await drag.up();
      await tester.pumpAndSettle();
      await waitForSave(tester);
      expect(savedTexts(store, 'n1').first, isNot('one'));
      expect(savedTexts(store, 'n1').toSet(), {'one', 'two', 'three'});
    });

    testWidgets('a block passes a taller last block at its middle', (
      tester,
    ) async {
      // Flutter's own list needs the dragged block's top edge to pass the
      // middle of the block below; with a tall last block that meant
      // dragging almost all the way past it.
      await store.save(
        Note(
          id: 'n1',
          title: 'Plan',
          blocks: [
            TextBlock(text: 'one'),
            TextBlock(text: 'two'),
            TextBlock(text: 'tall\n2\n3\n4\n5\n6'),
          ],
        ),
      );
      await openNote(tester);
      final talls = tester.getSize(find.byType(TextBlockEditor).last).height;
      expect(talls, greaterThan(150));

      final drag = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('block-handle')).at(1)),
      );
      await tester.pump(const Duration(milliseconds: 600));
      // Move a bit more than half the tall block's height, well short of
      // its full height.
      final distance = talls / 2 + 12;
      for (var moved = 0.0; moved < distance; moved += 6) {
        await drag.moveBy(const Offset(0, 6));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await drag.up();
      await tester.pumpAndSettle();
      await waitForSave(tester);
      expect(savedTexts(store, 'n1').map((t) => t.split('\n').first), [
        'one',
        'tall',
        'two',
      ]);
    });

    testWidgets('deletes a block and undoes it', (tester) async {
      await openNote(tester);
      await blockAction(tester, 1, 'Delete block');
      expect(find.text('two'), findsNothing);
      await waitForSave(tester);
      expect(savedTexts(store, 'n1'), ['one', 'three']);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      await waitForSave(tester);
      expect(savedTexts(store, 'n1'), ['one', 'two', 'three']);
    });

    testWidgets('the undo bar goes away on its own', (tester) async {
      await openNote(tester);
      await blockAction(tester, 1, 'Delete block');
      expect(find.text('Undo'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsNothing);
      await waitForSave(tester);
      expect(savedTexts(store, 'n1'), ['one', 'three']);
    });

    testWidgets('the bold button styles the selection and saves it', (
      tester,
    ) async {
      await openNote(tester);
      expect(find.byTooltip('Bold'), findsNothing);
      await tester.tap(blockFields().at(1));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Bold'), findsOneWidget);
      expect(find.byTooltip('Italic'), findsOneWidget);

      final controller = tester
          .widget<TextField>(blockFields().at(1))
          .controller!;
      controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 2,
      );
      await tester.pump();
      await tester.tap(find.byTooltip('Bold'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('format-bold')))
            .isSelected,
        isTrue,
      );
      await waitForSave(tester);
      final json = jsonDecode(store.files['n1']!) as Map<String, dynamic>;
      expect((json['blocks'] as List)[1], {
        'type': 'text',
        'text': 'two',
        'styles': [
          {'style': 'bold', 'start': 0, 'end': 2},
        ],
      });

      // Reopened, the text is still bold.
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Plan'));
      await tester.pumpAndSettle();
      final field = tester.state<EditableTextState>(
        find.descendant(
          of: blockFields().at(1),
          matching: find.byType(EditableText),
        ),
      );
      final span = field.buildTextSpan();
      final first = span.children!.first as TextSpan;
      expect(first.text, 'tw');
      expect(first.style!.fontWeight, FontWeight.bold);
      expect((span.children![1] as TextSpan).style!.fontWeight, isNull);
    });

    testWidgets('the bullet button makes the line a bullet and saves it', (
      tester,
    ) async {
      await openNote(tester);
      await tester.tap(blockFields().at(1));
      await tester.pumpAndSettle();
      final button = find.byKey(const Key('format-bullets'));
      expect(find.byTooltip('Bulleted list'), findsOneWidget);
      expect(tester.widget<IconButton>(button).isSelected, isFalse);

      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(tester.widget<IconButton>(button).isSelected, isTrue);
      await waitForSave(tester);
      expect(savedTexts(store, 'n1')[1], '• two');

      // Enter starts the next bullet.
      final controller = tester
          .widget<TextField>(blockFields().at(1))
          .controller!;
      controller.selection = const TextSelection.collapsed(offset: 5);
      await tester.pump();
      tester.testTextInput.enterText('• two\n');
      await tester.pumpAndSettle();
      expect(controller.text, '• two\n• ');

      // And the button again takes the bullet away.
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(controller.text, '• two\n');
      expect(tester.widget<IconButton>(button).isSelected, isFalse);
    });

    /// Answers clipboard reads with [text].
    void mockClipboard(WidgetTester tester, String? text) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => call.method == 'Clipboard.getData'
            ? (text == null ? null : {'text': text})
            : null,
      );
    }

    testWidgets('links selected text, opens the sheet again to edit it, '
        'and removes it', (tester) async {
      mockClipboard(tester, 'not a link');
      await openNote(tester);
      await tester.tap(blockFields().at(2));
      await tester.pumpAndSettle();
      final controller =
          tester.widget<TextField>(blockFields().at(2)).controller!
              as StyledTextController;
      controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 5,
      );
      await tester.pump();
      await tester.tap(find.byTooltip('Add link'));
      await tester.pumpAndSettle();
      expect(find.text('Add link'), findsWidgets);
      expect(find.byKey(const Key('link-label')), findsNothing);
      await tester.enterText(find.byKey(const Key('link-url')), 'kancil.app');
      await tester.pump();
      await tester.tap(find.byKey(const Key('link-save')));
      await tester.pumpAndSettle();

      // Back in the block, with the link chip in the bar.
      expect(controller.styleRanges, const [
        StyleRange('link', 0, 5, url: 'https://kancil.app'),
      ]);
      controller.selection = const TextSelection.collapsed(offset: 2);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('open-link')), findsOneWidget);
      expect(find.text('kancil.app'), findsOneWidget);
      await waitForSave(tester);
      final json = jsonDecode(store.files['n1']!) as Map<String, dynamic>;
      expect((json['blocks'] as List)[2]['styles'], [
        {'style': 'link', 'start': 0, 'end': 5, 'url': 'https://kancil.app'},
      ]);

      await tester.tap(find.byTooltip('Edit link'));
      await tester.pumpAndSettle();
      expect(find.text('https://kancil.app'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('link-url')),
        'https://example.com',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('link-save')));
      await tester.pumpAndSettle();
      expect(controller.styleRanges, const [
        StyleRange('link', 0, 5, url: 'https://example.com'),
      ]);

      controller.selection = const TextSelection.collapsed(offset: 2);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Remove link'));
      await tester.pumpAndSettle();
      expect(controller.styleRanges, isEmpty);
      expect(controller.text, 'three');
      expect(find.byKey(const Key('open-link')), findsNothing);
    });

    testWidgets('with nothing selected, a new link asks for its text', (
      tester,
    ) async {
      mockClipboard(tester, null);
      await openNote(tester);
      await tester.tap(blockFields().first);
      await tester.pumpAndSettle();
      final controller =
          tester.widget<TextField>(blockFields().first).controller!
              as StyledTextController;
      controller.selection = const TextSelection.collapsed(offset: 3);
      await tester.pump();
      await tester.tap(find.byTooltip('Add link'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('link-url')),
        'https://example.com/',
      );
      await tester.enterText(find.byKey(const Key('link-label')), 'site');
      await tester.pump();
      await tester.tap(find.byKey(const Key('link-save')));
      await tester.pumpAndSettle();
      expect(controller.text, 'onesite');
      expect(controller.styleRanges, const [
        StyleRange('link', 3, 7, url: 'https://example.com/'),
      ]);
      // Still editing the same block.
      expect(find.byTooltip('Delete block'), findsOneWidget);
    });

    testWidgets('the link sheet refuses an address that is not one', (
      tester,
    ) async {
      mockClipboard(tester, null);
      await openNote(tester);
      await tester.tap(blockFields().first);
      await tester.pumpAndSettle();
      final controller =
          tester.widget<TextField>(blockFields().first).controller!
              as StyledTextController;
      controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 3,
      );
      await tester.pump();
      await tester.tap(find.byTooltip('Add link'));
      await tester.pumpAndSettle();
      final save = find.byKey(const Key('link-save'));
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.enterText(find.byKey(const Key('link-url')), 'my site');
      await tester.pump();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(
        find.text('Enter a web address, like example.com'),
        findsOneWidget,
      );
      await tester.enterText(find.byKey(const Key('link-url')), 'mysite.com');
      await tester.pump();
      expect(find.text('Enter a web address, like example.com'), findsNothing);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(controller.styleRanges, const [
        StyleRange('link', 0, 3, url: 'https://mysite.com'),
      ]);
    });

    testWidgets('a link from a file that is not a web link is not opened', (
      tester,
    ) async {
      await store.save(
        Note(
          id: 'n1',
          title: 'Plan',
          blocks: [
            TextBlock(
              text: 'click',
              styles: const [
                StyleRange('link', 0, 5, url: 'javascript:alert(1)'),
              ],
            ),
          ],
        ),
      );
      await openNote(tester);
      await tester.tap(blockFields().first);
      await tester.pumpAndSettle();
      final controller = tester
          .widget<TextField>(blockFields().first)
          .controller!;
      controller.selection = const TextSelection.collapsed(offset: 2);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open-link')));
      await tester.pumpAndSettle();
      expect(find.text('Couldn’t open javascript:alert(1)'), findsOneWidget);
    });

    testWidgets('a new link starts with a web address from the clipboard', (
      tester,
    ) async {
      mockClipboard(tester, 'https://example.com/recipe');
      await openNote(tester);
      await tester.tap(blockFields().first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add link'));
      await tester.pumpAndSettle();
      expect(find.text('https://example.com/recipe'), findsOneWidget);
    });

    testWidgets('Ctrl+I makes the selection italic', (tester) async {
      await openNote(tester);
      await tester.tap(blockFields().first);
      await tester.pumpAndSettle();
      final controller = tester
          .widget<TextField>(blockFields().first)
          .controller!;
      controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 3,
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await waitForSave(tester);
      final json = jsonDecode(store.files['n1']!) as Map<String, dynamic>;
      expect((json['blocks'] as List)[0]['styles'], [
        {'style': 'italic', 'start': 0, 'end': 3},
      ]);
    });

    testWidgets('the formatting bar goes away when editing is done', (
      tester,
    ) async {
      await openNote(tester);
      await tester.tap(blockFields().first);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Bold'), findsOneWidget);
      await tester.tap(find.byTooltip('Done'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Bold'), findsNothing);
      // And when the edited block is deleted.
      await blockAction(tester, 0, 'Delete block');
      expect(find.byTooltip('Bold'), findsNothing);
    });

    testWidgets('deletes the last note, and Kancil rests again', (
      tester,
    ) async {
      await openNote(tester);
      await tester.tap(find.byTooltip('Note options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete note'));
      await tester.pumpAndSettle();
      expect(find.text('No notes yet'), findsOneWidget);
      expect(find.text('Note deleted'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(store.files, isEmpty);
    });
  });
}

/// The checklist's items, leaving out its "Add item" line.
Finder checklistFields() => find.descendant(
  of: find.byType(ChecklistBlockEditor),
  matching: find.byWidgetPredicate(
    (w) => w is TextField && w.key != const Key('checklist-add-item'),
  ),
);

List<Map<String, dynamic>> savedItems(MemoryNoteStore store, String id) {
  final json = jsonDecode(store.files[id]!) as Map<String, dynamic>;
  final block = (json['blocks'] as List).firstWhere(
    (b) => b['type'] == 'checklist',
  );
  return [for (final i in block['items'] as List) Map.from(i)];
}

void checklistTests() {
  group('checklist', () {
    late MemoryNoteStore store;

    Future<void> newChecklist(WidgetTester tester) async {
      store = MemoryNoteStore();
      await tester.pumpWidget(KancilApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New note'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-checklist-block')));
      await tester.pumpAndSettle();
    }

    testWidgets('Enter adds an item and focuses it', (tester) async {
      await newChecklist(tester);
      expect(checklistFields(), findsOneWidget);
      await tester.enterText(checklistFields().first, 'Milk');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(checklistFields(), findsNWidgets(2));
      expect(
        tester.widget<TextField>(checklistFields().at(1)).focusNode!.hasFocus,
        isTrue,
      );
      await tester.enterText(checklistFields().at(1), 'Bread');
      await waitForSave(tester);
      expect(savedItems(store, store.files.keys.single), [
        {'text': 'Milk', 'checked': false},
        {'text': 'Bread', 'checked': false},
      ]);
    });

    testWidgets('each checkbox is named after its item', (tester) async {
      final semantics = tester.ensureSemantics();
      await newChecklist(tester);
      final box = find.byType(Checkbox).first;
      expect(tester.getSemantics(box).label, 'Empty item');
      await tester.enterText(checklistFields().first, 'Milk');
      await tester.pump();
      expect(tester.getSemantics(box).label, 'Milk');
      semantics.dispose();
    });

    testWidgets('Enter in the middle splits the item', (tester) async {
      await newChecklist(tester);
      await tester.enterText(checklistFields().first, 'MilkBread');
      await tester.pump();
      final field = tester.widget<TextField>(checklistFields().first);
      field.controller!.selection = const TextSelection.collapsed(offset: 4);
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      await waitForSave(tester);
      expect(savedItems(store, store.files.keys.single).map((i) => i['text']), [
        'Milk',
        'Bread',
      ]);
    });

    testWidgets('Backspace on an empty item removes it', (tester) async {
      await newChecklist(tester);
      await tester.enterText(checklistFields().first, 'Milk');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(checklistFields(), findsNWidgets(2));

      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pumpAndSettle();
      expect(checklistFields(), findsOneWidget);
      final first = tester.widget<TextField>(checklistFields().first);
      expect(first.focusNode!.hasFocus, isTrue);
      expect(first.controller!.selection.baseOffset, 4);

      // The last item stays, so Backspace there does nothing.
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pumpAndSettle();
      expect(checklistFields(), findsOneWidget);
    });

    testWidgets('empty items go when the cursor leaves the checklist', (
      tester,
    ) async {
      await newChecklist(tester);
      await tester.enterText(checklistFields().first, 'Milk');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      await tester.enterText(checklistFields().at(1), 'Bread');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      // An empty item between two others, and one at the end.
      tester.widget<TextField>(checklistFields().at(1)).controller!.selection =
          const TextSelection.collapsed(offset: 0);
      tester
          .widget<TextField>(checklistFields().at(1))
          .focusNode!
          .requestFocus();
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(checklistFields(), findsNWidgets(4));

      // Moving between items keeps them.
      tester
          .widget<TextField>(checklistFields().first)
          .focusNode!
          .requestFocus();
      await tester.pumpAndSettle();
      expect(checklistFields(), findsNWidgets(4));

      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pumpAndSettle();
      expect(checklistFields(), findsNWidgets(2));
      await waitForSave(tester);
      expect(savedItems(store, store.files.keys.single), [
        {'text': 'Milk', 'checked': false},
        {'text': 'Bread', 'checked': false},
      ]);
    });

    testWidgets('an empty item goes when the note is closed', (tester) async {
      await newChecklist(tester);
      await tester.enterText(checklistFields().first, 'Milk');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(checklistFields(), findsNWidgets(2));
      await tester.pageBack();
      await tester.pumpAndSettle();
      await waitForSave(tester);
      expect(savedItems(store, store.files.keys.single), [
        {'text': 'Milk', 'checked': false},
      ]);
    });

    testWidgets('ticking an item saves it and strikes it through', (
      tester,
    ) async {
      await newChecklist(tester);
      await tester.enterText(checklistFields().first, 'Milk');
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await waitForSave(tester);
      expect(savedItems(store, store.files.keys.single), [
        {'text': 'Milk', 'checked': true},
      ]);
      final field = tester.widget<TextField>(checklistFields().first);
      expect(field.style!.decoration, TextDecoration.lineThrough);
    });

    testWidgets('grabbing the grip drags the item to a new place', (
      tester,
    ) async {
      store = MemoryNoteStore();
      await store.save(
        Note(
          id: 'c1',
          title: 'Shop',
          blocks: [
            ChecklistBlock(
              items: [
                ChecklistItem(text: 'Milk'),
                ChecklistItem(text: 'Bread'),
                ChecklistItem(text: 'Tempeh'),
              ],
            ),
          ],
        ),
      );
      await tester.pumpWidget(KancilApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Shop'));
      await tester.pumpAndSettle();

      final drag = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('item-grip')).first),
      );
      // A short hold, well under a long press.
      await tester.pump(const Duration(milliseconds: 200));
      for (var i = 0; i < 10; i++) {
        await drag.moveBy(const Offset(0, 12));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await drag.up();
      await tester.pumpAndSettle();
      await waitForSave(tester);
      final texts = savedItems(store, 'c1').map((i) => i['text']).toList();
      expect(texts.first, isNot('Milk'));
      expect(texts.toSet(), {'Milk', 'Bread', 'Tempeh'});
      expect(
        savedItems(store, 'c1').every((i) => i['checked'] == false),
        isTrue,
        reason: 'dragging must not tick an item',
      );
    });

    testWidgets('holding a checkbox no longer drags its item', (tester) async {
      store = MemoryNoteStore();
      await store.save(
        Note(
          id: 'c1',
          title: 'Shop',
          blocks: [
            ChecklistBlock(
              items: [
                ChecklistItem(text: 'Milk'),
                ChecklistItem(text: 'Bread'),
              ],
            ),
          ],
        ),
      );
      await tester.pumpWidget(KancilApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Shop'));
      await tester.pumpAndSettle();

      final drag = await tester.startGesture(
        tester.getCenter(find.byType(Checkbox).first),
      );
      await tester.pump(const Duration(milliseconds: 600));
      for (var i = 0; i < 10; i++) {
        await drag.moveBy(const Offset(0, 12));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await drag.up();
      await tester.pumpAndSettle();
      await waitForSave(tester);
      expect(savedItems(store, 'c1').map((i) => i['text']), ['Milk', 'Bread']);
    });

    testWidgets('while editing, swiping an item deletes it, with undo', (
      tester,
    ) async {
      store = MemoryNoteStore();
      await store.save(
        Note(
          id: 'c1',
          title: 'Shop',
          blocks: [
            ChecklistBlock(
              items: [
                ChecklistItem(text: 'Milk'),
                ChecklistItem(text: 'Bread'),
              ],
            ),
          ],
        ),
      );
      await tester.pumpWidget(KancilApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Shop'));
      await tester.pumpAndSettle();

      // Reading the note, a swipe does nothing.
      await tester.drag(find.text('Milk'), const Offset(-500, 0));
      await tester.pumpAndSettle();
      expect(find.text('Milk'), findsOneWidget);
      expect(find.text('Item deleted'), findsNothing);

      // Editing the checklist, it deletes the item.
      await tester.tap(find.text('Bread'));
      await tester.pumpAndSettle();
      await tester.drag(find.text('Milk'), const Offset(-500, 0));
      await tester.pumpAndSettle();
      expect(find.text('Milk'), findsNothing);
      expect(find.text('Item deleted'), findsOneWidget);
      await waitForSave(tester);
      expect(savedItems(store, 'c1').map((i) => i['text']), ['Bread']);

      await tester.tap(find.text('Undo'));
      await waitForSave(tester);
      expect(find.text('Milk'), findsOneWidget);
      expect(savedItems(store, 'c1').map((i) => i['text']), ['Milk', 'Bread']);
    });

    testWidgets('tapping an item puts the cursor in it', (tester) async {
      await newChecklist(tester);
      await tester.enterText(checklistFields().first, 'Milk');
      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Milk'));
      await tester.pump();
      expect(
        tester.widget<TextField>(checklistFields().first).focusNode!.hasFocus,
        isTrue,
      );
    });

    testWidgets('while editing, typing in "Add item" adds items there', (
      tester,
    ) async {
      final addItem = find.byKey(const Key('checklist-add-item'));
      await newChecklist(tester);
      await tester.enterText(checklistFields().first, 'Milk');
      await tester.pumpAndSettle();
      expect(addItem, findsOneWidget);

      await tester.tap(addItem);
      await tester.enterText(addItem, 'Bread');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(checklistFields(), findsNWidgets(2));
      expect(find.text('Bread'), findsOneWidget);
      // The line is empty again, with the cursor, for the next item.
      final add = tester.widget<TextField>(addItem);
      expect(add.controller!.text, isEmpty);
      expect(add.focusNode!.hasFocus, isTrue);

      await tester.enterText(addItem, 'Eggs');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await waitForSave(tester);
      expect(savedItems(store, store.files.keys.single), [
        {'text': 'Milk', 'checked': false},
        {'text': 'Bread', 'checked': false},
        {'text': 'Eggs', 'checked': false},
      ]);

      // Enter on an empty line adds nothing.
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(checklistFields(), findsNWidgets(3));

      // Reading the note, the line is gone.
      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pumpAndSettle();
      expect(addItem, findsNothing);
    });

    testWidgets('"Add item" fills a blank checklist first', (tester) async {
      final addItem = find.byKey(const Key('checklist-add-item'));
      await newChecklist(tester);
      await tester.tap(addItem);
      await tester.enterText(addItem, 'Milk');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await waitForSave(tester);
      expect(checklistFields(), findsOneWidget);
      expect(savedItems(store, store.files.keys.single), [
        {'text': 'Milk', 'checked': false},
      ]);
    });

    testWidgets('text left in "Add item" is kept as the cursor leaves', (
      tester,
    ) async {
      final addItem = find.byKey(const Key('checklist-add-item'));
      await newChecklist(tester);
      await tester.enterText(checklistFields().first, 'Milk');
      await tester.tap(addItem);
      await tester.enterText(addItem, 'Bread');
      FocusManager.instance.primaryFocus!.unfocus();
      await waitForSave(tester);
      expect(addItem, findsNothing);
      expect(savedItems(store, store.files.keys.single), [
        {'text': 'Milk', 'checked': false},
        {'text': 'Bread', 'checked': false},
      ]);
    });

    testWidgets('text left in "Add item" is kept when the note closes', (
      tester,
    ) async {
      final addItem = find.byKey(const Key('checklist-add-item'));
      await newChecklist(tester);
      await tester.enterText(checklistFields().first, 'Milk');
      await tester.tap(addItem);
      await tester.enterText(addItem, 'Bread');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(savedItems(store, store.files.keys.single), [
        {'text': 'Milk', 'checked': false},
        {'text': 'Bread', 'checked': false},
      ]);
    });

    testWidgets('"Add item" is named for screen readers', (tester) async {
      final semantics = tester.ensureSemantics();
      await newChecklist(tester);
      expect(find.bySemanticsLabel('Add item'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a new note with an empty checklist is not kept', (
      tester,
    ) async {
      await newChecklist(tester);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(store.files, isEmpty);
    });
  });
}
