// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/backup/backup.dart';
import 'package:kancil/backup/zip.dart';
import 'package:kancil/main.dart';
import 'package:kancil/models/block.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/screens/backup_screen.dart';
import 'package:kancil/screens/note_screen.dart';
import 'package:kancil/storage/note_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backup_platform.dart';
import 'support/memory_note_store.dart';
import 'support/memory_zip.dart';

/// A phone with one note that has two pictures.
Future<MemoryNoteStore> phoneWithTrip() async {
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
  return store;
}

Future<Uint8List> sharedFileOf(NoteStore store, String id) async {
  final sink = MemoryZipSink();
  await writeSharedNote(store, (await store.load(id))!, ZipWriter(sink));
  return sink.bytes;
}

Future<Uint8List> backupOf(NoteStore store) async {
  final sink = MemoryZipSink();
  await writeBackup(store, ZipWriter(sink));
  return sink.bytes;
}

final addButton = find.widgetWithText(FilledButton, 'Add note');

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('sharing', () {
    testWidgets('the share button sends the note as a Kancil file', (
      tester,
    ) async {
      final platform = FakeBackupPlatform();
      final store = await phoneWithTrip();
      await tester.pumpWidget(KancilApp(store: store, backup: platform));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trip to Yogyakarta'));
      await tester.pumpAndSettle();

      // A change typed just now goes along.
      await tester.enterText(
        find.byKey(const Key('note-title')),
        'Trip to Yogya',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Share note'));
      await tester.pumpAndSettle();

      expect(platform.sharedName, 'Trip to Yogya.kancil');
      final backup = await Backup.read(
        await ZipReader.open(MemoryZipSource(platform.shared!)),
      );
      expect(backup.isSharedNote, isTrue);
      expect(backup.notes.single.title, 'Trip to Yogya');
      expect(backup.contents.pictures, 2);
    });

    testWidgets('an empty note cannot be shared', (tester) async {
      await tester.pumpWidget(
        KancilApp(store: MemoryNoteStore(), backup: FakeBackupPlatform()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('New note'));
      await tester.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final button = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.share_outlined),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('there is no share button where Kancil cannot share', (
      tester,
    ) async {
      await tester.pumpWidget(KancilApp(store: await phoneWithTrip()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trip to Yogyakarta'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Share note'), findsNothing);
      expect(find.byTooltip('Note options'), findsOneWidget);
    });

    testWidgets('a failure says so', (tester) async {
      final platform = FakeBackupPlatform()..shareError = Exception('no');
      await tester.pumpWidget(
        KancilApp(store: await phoneWithTrip(), backup: platform),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trip to Yogyakarta'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Share note'));
      await tester.pumpAndSettle();
      expect(find.text('Couldn’t share the note'), findsOneWidget);
    });
  });

  group('opening a shared note', () {
    testWidgets('adds it as a new note and opens it', (tester) async {
      final bytes = await sharedFileOf(await phoneWithTrip(), 'trip');
      final platform = FakeBackupPlatform();
      final store = MemoryNoteStore();
      await tester.pumpWidget(KancilApp(store: store, backup: platform));
      await tester.pumpAndSettle();

      platform.openWith(bytes, name: 'Trip to Yogyakarta.kancil');
      await tester.pumpAndSettle();
      expect(
        find.text('Add “Trip to Yogyakarta” to your notes?'),
        findsOneWidget,
      );
      expect(find.text('2 pictures'), findsOneWidget);

      await tester.tap(addButton);
      await tester.pumpAndSettle();
      expect(find.byType(NoteScreen), findsOneWidget);
      expect(find.text('Borobudur at sunrise'), findsOneWidget);
      expect(store.files, hasLength(1));
      expect(store.images, hasLength(2));
      expect(platform.closed, 1, reason: 'the file is let go');
    });

    testWidgets('a file Kancil was started with is offered at once', (
      tester,
    ) async {
      final phone = await phoneWithTrip();
      final platform = FakeBackupPlatform()
        ..startWith(await sharedFileOf(phone, 'trip'));
      await tester.pumpWidget(KancilApp(store: phone, backup: platform));
      await tester.pumpAndSettle();
      expect(
        find.text('Add “Trip to Yogyakarta” to your notes?'),
        findsOneWidget,
      );
      await tester.tap(addButton);
      await tester.pumpAndSettle();
      expect(
        phone.files,
        hasLength(2),
        reason: 'the copy is added next to the original',
      );
      expect(jsonDecode(phone.files['trip']!)['title'], 'Trip to Yogyakarta');
    });

    testWidgets('a note being edited is closed and saved first', (
      tester,
    ) async {
      final phone = await phoneWithTrip();
      final platform = FakeBackupPlatform();
      await tester.pumpWidget(KancilApp(store: phone, backup: platform));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trip to Yogyakarta'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('note-title')), 'Changed');

      platform.openWith(await sharedFileOf(await phoneWithTrip(), 'trip'));
      await tester.pumpAndSettle();
      expect(find.byType(NoteScreen), findsNothing);
      expect(jsonDecode(phone.files['trip']!)['title'], 'Changed');
      expect(
        find.text('Add “Trip to Yogyakarta” to your notes?'),
        findsOneWidget,
      );
    });

    testWidgets('cancelling adds nothing', (tester) async {
      final platform = FakeBackupPlatform();
      final store = MemoryNoteStore();
      await tester.pumpWidget(KancilApp(store: store, backup: platform));
      await tester.pumpAndSettle();
      platform.openWith(await sharedFileOf(await phoneWithTrip(), 'trip'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(store.files, isEmpty);
      expect(platform.closed, 1);
    });

    testWidgets('a backup opened this way is offered as a restore', (
      tester,
    ) async {
      final platform = FakeBackupPlatform();
      final store = MemoryNoteStore();
      await tester.pumpWidget(KancilApp(store: store, backup: platform));
      await tester.pumpAndSettle();
      platform.openWith(await backupOf(await phoneWithTrip()));
      await tester.pumpAndSettle();
      expect(find.text('Restore this backup?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Restore'));
      await tester.pumpAndSettle();
      expect(find.text('1 note restored'), findsOneWidget);
      expect(store.files.keys, ['trip']);
    });

    testWidgets('a file that is not a Kancil file says so', (tester) async {
      final platform = FakeBackupPlatform();
      final store = MemoryNoteStore();
      await tester.pumpWidget(KancilApp(store: store, backup: platform));
      await tester.pumpAndSettle();
      platform.openWith(
        Uint8List.fromList(utf8.encode('holiday photos')),
        name: 'holiday.zip',
      );
      await tester.pumpAndSettle();
      expect(find.text('Kancil can’t read this file'), findsOneWidget);
      expect(
        find.textContaining('“holiday.zip” isn’t a Kancil file'),
        findsOneWidget,
      );
      expect(find.text('Choose another file'), findsNothing);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(store.files, isEmpty);
    });
  });

  test('the message after adding a shared note names it', () async {
    final note = Note(id: 'x', title: 'Trip to Yogyakarta');
    expect(
      restoreMessage(RestoreResult(added: 1, sharedNote: note)),
      '“Trip to Yogyakarta” added to your notes',
    );
    expect(
      restoreMessage(
        RestoreResult(added: 1, sharedNote: note, missingPictures: 1),
      ),
      '“Trip to Yogyakarta” added to your notes. 1 picture couldn’t be '
      'restored.',
    );
  });
}
