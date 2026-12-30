// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/backup/backup.dart';
import 'package:kancil/backup/backup_platform.dart';
import 'package:kancil/backup/zip.dart';
import 'package:kancil/main.dart';
import 'package:kancil/models/block.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/screens/backup_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backup_platform.dart';
import 'support/memory_note_store.dart';
import 'support/memory_zip.dart';

Note todoNote(String id, List<String> tasks, DateTime updated) => Note(
  id: id,
  title: 'To do',
  pinned: Note.todoPin,
  created: DateTime(2026),
  updated: updated,
  blocks: [
    ChecklistBlock(items: [for (final t in tasks) ChecklistItem(text: t)]),
  ],
);

/// Two notes, two pictures and a To do list with two tasks.
Future<MemoryNoteStore> fullPhone() async {
  final store = MemoryNoteStore();
  final a = await store.saveImage(Uint8List.fromList([1, 2, 3]));
  final b = await store.saveImage(Uint8List.fromList([4, 5, 6]));
  await store.save(
    Note(
      id: 'trip',
      title: 'Trip to Yogyakarta',
      updated: DateTime(2026, 12, 21),
      blocks: [
        TextBlock(text: 'Borobudur at sunrise'),
        ImageBlock(
          images: [
            ImageItem(file: a),
            ImageItem(file: b),
          ],
        ),
      ],
    ),
  );
  await store.save(
    Note(
      id: 'groceries',
      title: 'Weekend groceries',
      updated: DateTime(2026, 12, 20),
      blocks: [TextBlock(text: 'Tempeh')],
    ),
  );
  await store.save(
    todoNote('todo-old', ['Buy palm sugar', 'Call Ibu'], DateTime(2026, 12, 1)),
  );
  return store;
}

Future<Uint8List> backupBytes(MemoryNoteStore store) async {
  final sink = MemoryZipSink();
  await writeBackup(store, ZipWriter(sink));
  return sink.bytes;
}

final restoreButton = find.widgetWithText(FilledButton, 'Restore');

Future<void> openBackupScreen(WidgetTester tester) async {
  await tester.tap(find.byTooltip('More options'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Back up and restore'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the ⋮ menu opens Back up and restore', (tester) async {
    final store = await fullPhone();
    await tester.pumpWidget(
      KancilApp(store: store, backup: FakeBackupPlatform()),
    );
    await tester.pumpAndSettle();
    await openBackupScreen(tester);

    expect(find.byType(BackupScreen), findsOneWidget);
    expect(find.text('Everything in one file'), findsOneWidget);
    expect(find.text('2 notes'), findsOneWidget);
    expect(find.text('2 pictures'), findsOneWidget);
    expect(find.text('Your To do list'), findsOneWidget);
    expect(find.text('Under 1 MB'), findsOneWidget);
    expect(find.text('No backup yet'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(BackupScreen), findsNothing);
  });

  testWidgets('the ⋮ menu has no backups where they are not supported', (
    tester,
  ) async {
    await tester.pumpWidget(KancilApp(store: await fullPhone()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    expect(find.text('Back up and restore'), findsNothing);
    expect(find.text('About Kancil'), findsOneWidget);
  });

  testWidgets('About Kancil shows the license notice and the licenses', (
    tester,
  ) async {
    await tester.pumpWidget(
      KancilApp(store: MemoryNoteStore(), backup: FakeBackupPlatform()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('About Kancil'));
    await tester.pumpAndSettle();

    expect(find.textContaining('GNU General Public License'), findsOneWidget);
    expect(find.textContaining('NO WARRANTY'), findsOneWidget);

    await tester.tap(find.text('View licenses'));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
  });

  testWidgets('an empty home screen has the menu, and nothing more', (
    tester,
  ) async {
    await tester.pumpWidget(
      KancilApp(store: MemoryNoteStore(), backup: FakeBackupPlatform()),
    );
    await tester.pumpAndSettle();
    expect(find.text('No notes yet'), findsOneWidget);
    expect(find.byTooltip('More options'), findsOneWidget);
    expect(find.textContaining('Restore'), findsNothing);
  });

  group('saving', () {
    testWidgets('saves the file and remembers when and where', (tester) async {
      final store = await fullPhone();
      final platform = FakeBackupPlatform();
      await tester.pumpWidget(KancilApp(store: store, backup: platform));
      await tester.pumpAndSettle();
      await openBackupScreen(tester);

      await tester.tap(find.text('Save a backup'));
      await tester.pumpAndSettle();
      expect(find.text('Backup saved'), findsOneWidget);
      expect(
        find.textContaining(
          RegExp(r'^Last backup today at \d\d:\d\d, in Drive$'),
        ),
        findsOneWidget,
      );
      expect(platform.savedName, backupFileName(DateTime.now()));

      // The file holds the notes.
      final newPhone = MemoryNoteStore();
      final backup = await Backup.read(
        await ZipReader.open(MemoryZipSource(platform.saved!)),
      );
      await restoreBackup(newPhone, backup);
      expect(newPhone.files, store.files);

      // Still known after leaving and coming back.
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await openBackupScreen(tester);
      expect(find.textContaining('Last backup today'), findsOneWidget);
    });

    testWidgets('the backup holds To do changes not saved yet', (tester) async {
      final store = await fullPhone();
      final platform = FakeBackupPlatform();
      await tester.pumpWidget(KancilApp(store: store, backup: platform));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Call Ibu').first);
      await tester.pump();
      // Tick a task, then go straight to backing up.
      await tester.tap(find.byType(Checkbox).first);
      await tester.pump();
      await openBackupScreen(tester);
      await tester.tap(find.text('Save a backup'));
      await tester.pumpAndSettle();
      final backup = await Backup.read(
        await ZipReader.open(MemoryZipSource(platform.saved!)),
      );
      final list = backup.todo!.blocks.single as ChecklistBlock;
      expect(list.items.first.checked, isTrue);
    });

    testWidgets('cancelling the picker changes nothing', (tester) async {
      final platform = FakeBackupPlatform()..saveAnswer = null;
      await tester.pumpWidget(
        KancilApp(store: await fullPhone(), backup: platform),
      );
      await tester.pumpAndSettle();
      await openBackupScreen(tester);
      await tester.tap(find.text('Save a backup'));
      await tester.pumpAndSettle();
      expect(find.text('Backup saved'), findsNothing);
      expect(find.text('No backup yet'), findsOneWidget);
    });

    testWidgets('a failure says so', (tester) async {
      final platform = FakeBackupPlatform()..saveError = Exception('disk full');
      await tester.pumpWidget(
        KancilApp(store: await fullPhone(), backup: platform),
      );
      await tester.pumpAndSettle();
      await openBackupScreen(tester);
      await tester.tap(find.text('Save a backup'));
      await tester.pumpAndSettle();
      expect(find.text('Couldn’t save the backup'), findsOneWidget);
      expect(find.text('No backup yet'), findsOneWidget);
      expect(find.text('Save a backup'), findsOneWidget, reason: 'can retry');
    });
  });

  // Android may stop Kancil while the save picker is open and start it
  // again when the picker closes. The backup is then saved natively and
  // the home screen says how it went.
  group('saving after Android restarted Kancil', () {
    testWidgets('says the backup was saved and remembers it', (tester) async {
      final platform = FakeBackupPlatform()
        ..startWithFinishedSave(const SavedBackup(place: 'Drive'));
      await tester.pumpWidget(
        KancilApp(store: await fullPhone(), backup: platform),
      );
      await tester.pumpAndSettle();
      expect(find.text('Backup saved'), findsOneWidget);

      await openBackupScreen(tester);
      expect(
        find.textContaining(
          RegExp(r'^Last backup today at \d\d:\d\d, in Drive$'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a save finished while Kancil runs says so too', (
      tester,
    ) async {
      final platform = FakeBackupPlatform();
      await tester.pumpWidget(
        KancilApp(store: await fullPhone(), backup: platform),
      );
      await tester.pumpAndSettle();
      expect(find.text('Backup saved'), findsNothing);

      platform.finishSave(const SavedBackup());
      await tester.pumpAndSettle();
      expect(find.text('Backup saved'), findsOneWidget);
      await openBackupScreen(tester);
      expect(find.textContaining('Last backup today'), findsOneWidget);
    });

    testWidgets('a failure says so', (tester) async {
      final platform = FakeBackupPlatform()
        ..startWithFinishedSave(Exception('gone'));
      await tester.pumpWidget(
        KancilApp(store: await fullPhone(), backup: platform),
      );
      await tester.pumpAndSettle();
      expect(find.text('Couldn’t save the backup'), findsOneWidget);
      await openBackupScreen(tester);
      expect(find.text('No backup yet'), findsOneWidget);
    });

    testWidgets('each save is told once', (tester) async {
      final platform = FakeBackupPlatform()
        ..startWithFinishedSave(const SavedBackup());
      await tester.pumpWidget(
        KancilApp(store: await fullPhone(), backup: platform),
      );
      await tester.pumpAndSettle();
      expect(await platform.takeFinishedSave(), isNull);
    });
  });

  group('restoring', () {
    testWidgets('on a new phone, every note comes back', (tester) async {
      final platform = FakeBackupPlatform()
        ..toOpen = await backupBytes(await fullPhone());
      final store = MemoryNoteStore();
      await tester.pumpWidget(KancilApp(store: store, backup: platform));
      await tester.pumpAndSettle();
      await openBackupScreen(tester);

      await tester.tap(find.text('Open a backup file'));
      await tester.pumpAndSettle();
      expect(find.text('Restore this backup?'), findsOneWidget);
      expect(find.textContaining(RegExp(r'^Saved today at')), findsOneWidget);
      expect(find.text('2 notes'), findsWidgets);
      expect(find.text('2 pictures'), findsWidgets);
      expect(find.text('To do list'), findsOneWidget);
      expect(find.text('2 tasks'), findsOneWidget);

      await tester.tap(restoreButton);
      await tester.pumpAndSettle();
      expect(find.byType(BackupScreen), findsNothing);
      expect(
        find.text('2 notes restored · To do list restored'),
        findsOneWidget,
      );
      expect(find.text('Trip to Yogyakarta'), findsOneWidget);
      expect(find.text('Weekend groceries'), findsOneWidget);
      expect(find.text('Buy palm sugar'), findsOneWidget);
      expect(store.images, hasLength(2));
      expect(platform.closed, 1, reason: 'the file is let go');
    });

    testWidgets('notes restored before a failure show on the home screen', (
      tester,
    ) async {
      final platform = FakeBackupPlatform()
        ..toOpen = await backupBytes(await fullPhone());
      final store = _FailingStore(savesBeforeFailing: 1);
      await tester.pumpWidget(KancilApp(store: store, backup: platform));
      await tester.pumpAndSettle();
      await openBackupScreen(tester);

      await tester.tap(find.text('Open a backup file'));
      await tester.pumpAndSettle();
      await tester.tap(restoreButton);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('The notes restored so far are kept'),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(BackupScreen), findsNothing);
      expect(find.text('Trip to Yogyakarta'), findsOneWidget);
    });

    testWidgets('the To do tasks join the list on the phone', (tester) async {
      final platform = FakeBackupPlatform()
        ..toOpen = await backupBytes(await fullPhone());
      final store = MemoryNoteStore();
      await store.save(
        todoNote('todo-new', ['Water the plants'], DateTime(2026, 12, 22)),
      );
      await tester.pumpWidget(KancilApp(store: store, backup: platform));
      await tester.pumpAndSettle();
      await openBackupScreen(tester);
      await tester.tap(find.text('Open a backup file'));
      await tester.pumpAndSettle();
      await tester.tap(restoreButton);
      await tester.pumpAndSettle();

      expect(
        find.text('2 notes restored · 2 tasks added to To do'),
        findsOneWidget,
      );
      for (final task in ['Water the plants', 'Buy palm sugar', 'Call Ibu']) {
        expect(find.text(task), findsOneWidget);
      }
      expect(store.files.keys, isNot(contains('todo-old')));
    });

    testWidgets('tasks deleted after the backup come back', (tester) async {
      final store = await fullPhone();
      final platform = FakeBackupPlatform();
      await tester.pumpWidget(KancilApp(store: store, backup: platform));
      await tester.pumpAndSettle();
      await openBackupScreen(tester);
      await tester.tap(find.text('Save a backup'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      // Delete both tasks from the card, then add a new one.
      for (final task in ['Buy palm sugar', 'Call Ibu']) {
        await tester.drag(find.text(task), const Offset(-600, 0));
        await tester.pumpAndSettle();
      }
      expect(find.text('Buy palm sugar'), findsNothing);
      expect(find.text('Call Ibu'), findsNothing);
      ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first))
          .hideCurrentSnackBar();
      await tester.pumpAndSettle();

      platform.toOpen = platform.saved;
      await openBackupScreen(tester);
      await tester.tap(find.text('Open a backup file'));
      await tester.pumpAndSettle();
      await tester.tap(restoreButton);
      await tester.pumpAndSettle();

      expect(find.text('2 tasks added to To do'), findsOneWidget);
      expect(find.text('Buy palm sugar'), findsOneWidget);
      expect(find.text('Call Ibu'), findsOneWidget);
    });

    testWidgets('restoring the same backup again says nothing is new', (
      tester,
    ) async {
      final phone = await fullPhone();
      final platform = FakeBackupPlatform()..toOpen = await backupBytes(phone);
      await tester.pumpWidget(KancilApp(store: phone, backup: platform));
      await tester.pumpAndSettle();
      await openBackupScreen(tester);
      await tester.tap(find.text('Open a backup file'));
      await tester.pumpAndSettle();
      await tester.tap(restoreButton);
      await tester.pumpAndSettle();
      expect(find.text('Every note was already here'), findsOneWidget);
    });

    testWidgets('cancelling changes nothing and lets go of the file', (
      tester,
    ) async {
      final platform = FakeBackupPlatform()
        ..toOpen = await backupBytes(await fullPhone());
      final store = MemoryNoteStore();
      await tester.pumpWidget(KancilApp(store: store, backup: platform));
      await tester.pumpAndSettle();
      await openBackupScreen(tester);
      await tester.tap(find.text('Open a backup file'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(BackupScreen), findsOneWidget);
      expect(store.files, isEmpty);
      expect(platform.closed, 1);
    });

    testWidgets('a file that is not a backup says so', (tester) async {
      final platform = FakeBackupPlatform()
        ..toOpen = Uint8List.fromList(utf8.encode('holiday photos'))
        ..openName = 'holiday.zip';
      final store = MemoryNoteStore();
      await tester.pumpWidget(KancilApp(store: store, backup: platform));
      await tester.pumpAndSettle();
      await openBackupScreen(tester);
      await tester.tap(find.text('Open a backup file'));
      await tester.pumpAndSettle();
      expect(find.text('Kancil can’t read this file'), findsOneWidget);
      expect(
        find.textContaining('“holiday.zip” isn’t a Kancil file'),
        findsOneWidget,
      );

      // "Choose another file" opens the picker again.
      platform.toOpen = null;
      await tester.tap(find.text('Choose another file'));
      await tester.pumpAndSettle();
      expect(platform.opened, 2);
      expect(store.files, isEmpty);
    });

    testWidgets('a backup from a newer Kancil asks for an update', (
      tester,
    ) async {
      final sink = MemoryZipSink();
      final zip = ZipWriter(sink);
      await zip.addFile(
        manifestName,
        utf8.encode('{"format": "kancil-backup", "version": 9}'),
      );
      await zip.finish();
      final platform = FakeBackupPlatform()..toOpen = sink.bytes;
      await tester.pumpWidget(
        KancilApp(store: MemoryNoteStore(), backup: platform),
      );
      await tester.pumpAndSettle();
      await openBackupScreen(tester);
      await tester.tap(find.text('Open a backup file'));
      await tester.pumpAndSettle();
      expect(find.text('Update Kancil first'), findsOneWidget);
      expect(find.text('Choose another file'), findsNothing);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.byType(BackupScreen), findsOneWidget);
    });
  });

  testWidgets('fits with very large text', (tester) async {
    // A phone, 411 by 891 points.
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final platform = FakeBackupPlatform()
      ..toOpen = await backupBytes(await fullPhone());
    await tester.pumpWidget(
      KancilApp(store: await fullPhone(), backup: platform),
    );
    await tester.pumpAndSettle();
    await openBackupScreen(tester);
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text('Open a backup file'),
      300,
      scrollable: find.descendant(
        of: find.byType(BackupScreen),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.ensureVisible(find.text('Open a backup file'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open a backup file'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(restoreButton, findsOneWidget);
  });

  testWidgets('the screen meets the tap target and label guidelines', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      KancilApp(store: await fullPhone(), backup: FakeBackupPlatform()),
    );
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await openBackupScreen(tester);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    semantics.dispose();
  });

  group('messages', () {
    test('say what was restored', () {
      expect(restoreMessage(const RestoreResult(added: 1)), '1 note restored');
      expect(
        restoreMessage(
          const RestoreResult(added: 2, updated: 1, tasksAdded: 1),
        ),
        '3 notes restored · 1 task added to To do',
      );
      expect(
        restoreMessage(const RestoreResult(alreadyHere: 4)),
        'Every note was already here',
      );
      expect(restoreMessage(const RestoreResult()), 'The backup has no notes');
      expect(
        restoreMessage(
          const RestoreResult(added: 5, missingPictures: 2, unreadableNotes: 1),
        ),
        '5 notes restored. 2 pictures couldn’t be restored, 1 note '
        'couldn’t be read.',
      );
    });

    test('say when the last backup was', () {
      final now = DateTime(2026, 12, 22, 18, 30);
      expect(
        lastBackupLabel(DateTime(2026, 12, 22, 18, 20), 'Drive', now: now),
        'Last backup today at 18:20, in Drive',
      );
      expect(
        lastBackupLabel(DateTime(2026, 12, 21, 9, 5), null, now: now),
        'Last backup yesterday at 09:05',
      );
      expect(
        lastBackupLabel(DateTime(2026, 11, 3, 7, 0), 'Downloads', now: now),
        'Last backup on 3 Nov at 07:00, in Downloads',
      );
      expect(
        lastBackupLabel(DateTime(2025, 11, 3, 7, 0), null, now: now),
        'Last backup on 3 Nov 2025 at 07:00',
      );
    });

    test('sizes', () {
      expect(formatSize(1000), 'Under 1 MB');
      expect(formatSize(18 * 1024 * 1024 + 300000), 'About 18 MB');
    });
  });

  test('the platform helper closes once', () async {
    var closed = 0;
    final opened = OpenedBackup(
      backup: await Backup.read(
        await ZipReader.open(
          MemoryZipSource(await backupBytes(MemoryNoteStore())),
        ),
      ),
      onClose: () async => closed++,
    );
    await opened.close();
    await opened.close();
    expect(closed, 1);
  });
}

/// Saves [savesBeforeFailing] notes, then fails every save after.
class _FailingStore extends MemoryNoteStore {
  _FailingStore({required this.savesBeforeFailing});

  int savesBeforeFailing;

  @override
  Future<void> save(Note note) async {
    if (savesBeforeFailing-- <= 0) throw StateError('Disk full');
    await super.save(note);
  }
}
