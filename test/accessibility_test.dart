// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/main.dart';
import 'package:kancil/models/block.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/storage/note_store.dart';

import 'support/memory_note_store.dart';

/// A to-do list and a note with each kind of text block.
MemoryNoteStore sampleStore() {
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
            ChecklistItem(text: 'Buy palm sugar'),
            ChecklistItem(text: 'Water plants', checked: true),
          ],
        ),
      ],
    ),
  );
  store.files['trip'] = encodeNote(
    Note(
      id: 'trip',
      title: 'Trip to Bogor',
      created: DateTime(2026, 12, 10),
      blocks: [
        TextBlock(text: 'Pack light.'),
        ChecklistBlock(
          items: [
            ChecklistItem(text: 'Train tickets'),
            ChecklistItem(text: 'Sunscreen'),
          ],
        ),
        TableBlock(
          rows: [
            ['Day', 'Plan'],
            ['Sat', 'Garden'],
          ],
          header: true,
        ),
      ],
    ),
  );
  return store;
}

Future<void> openTrip(WidgetTester tester) async {
  await tester.tap(find.text('Trip to Bogor'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the home screen meets the tap target guidelines', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(KancilApp(store: sampleStore()));
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantics.dispose();
  });

  testWidgets('a note meets the tap target guidelines', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(KancilApp(store: sampleStore()));
    await tester.pumpAndSettle();
    await openTrip(tester);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantics.dispose();
  });

  testWidgets('the to-do fold says whether it is open', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(KancilApp(store: sampleStore()));
    await tester.pumpAndSettle();
    final fold = find.semantics.byLabel(RegExp('^To do'));
    var data = fold.evaluate().single.getSemanticsData();
    expect(data.flagsCollection.isButton, isTrue);
    expect(data.flagsCollection.isExpanded.toBoolOrNull(), isTrue);
    tester.semantics.tap(fold);
    await tester.pumpAndSettle();
    data = fold.evaluate().single.getSemanticsData();
    expect(data.flagsCollection.isExpanded.toBoolOrNull(), isFalse);
    semantics.dispose();
  });

  testWidgets('table cells say their column and row', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(KancilApp(store: sampleStore()));
    await tester.pumpAndSettle();
    await openTrip(tester);
    expect(find.semantics.byLabel('Column 2 header'), findsOne);
    expect(find.semantics.byLabel('Day, row 1'), findsOne);
    expect(find.semantics.byLabel('Plan, row 1'), findsOne);
    semantics.dispose();
  });

  testWidgets('the drag handle is not read, but blocks can still move', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(KancilApp(store: sampleStore()));
    await tester.pumpAndSettle();
    await openTrip(tester);
    expect(find.semantics.byLabel('Drag handle'), findsNothing);
    expect(
      find.semantics.byPredicate(
        (node) =>
            node.getSemanticsData().customSemanticsActionIds?.isNotEmpty ??
            false,
      ),
      findsWidgets,
    );
    semantics.dispose();
  });

  testWidgets('checklist grips are not read, but items can still move', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(KancilApp(store: sampleStore()));
    await tester.pumpAndSettle();
    await openTrip(tester);
    Set<String> actionsOf(String label) {
      final node = tester.getSemantics(find.bySemanticsLabel(label));
      final ids = node.getSemanticsData().customSemanticsActionIds ?? [];
      return {
        for (final id in ids) CustomSemanticsAction.getAction(id)!.label!,
      };
    }

    expect(actionsOf('Train tickets'), {
      'Move down',
      'Move to bottom',
      'Delete item',
    });
    expect(actionsOf('Sunscreen'), {'Move to top', 'Move up', 'Delete item'});

    // Doing Move up puts Sunscreen first.
    final node = tester.getSemantics(find.bySemanticsLabel('Sunscreen'));
    final moveUp = node.getSemanticsData().customSemanticsActionIds!.firstWhere(
      (id) => CustomSemanticsAction.getAction(id)!.label == 'Move up',
    );
    tester
        .renderObject(find.text('Sunscreen'))
        .owner!
        .semanticsOwner!
        .performAction(node.id, SemanticsAction.customAction, moveUp);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Sunscreen')).dy,
      lessThan(tester.getTopLeft(find.text('Train tickets')).dy),
    );
    semantics.dispose();
  });
}
