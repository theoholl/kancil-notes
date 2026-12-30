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
import 'package:kancil/backup/zip_io.dart';
import 'package:kancil/models/block.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/storage/note_store.dart';

import 'support/memory_note_store.dart';
import 'support/memory_zip.dart';

final created = DateTime.utc(2026, 12, 22, 11, 20);

Future<Uint8List> backupOf(NoteStore store) async {
  final sink = MemoryZipSink();
  await writeBackup(store, ZipWriter(sink), now: created);
  return sink.bytes;
}

Future<Backup> open(Uint8List bytes) async => Backup.read(
  await ZipReader.open(MemoryZipSource(bytes), inflate: inflateRaw),
);

/// A zip with exactly [files], for backups made by hand.
Future<Uint8List> zipOf(Map<String, Object> files) async {
  final sink = MemoryZipSink();
  final zip = ZipWriter(sink);
  for (final MapEntry(:key, :value) in files.entries) {
    final bytes = value is String
        ? utf8.encode(value)
        : value is Map
        ? utf8.encode(jsonEncode(value))
        : value as List<int>;
    await zip.addFile(key, Uint8List.fromList(bytes));
  }
  await zip.finish();
  return sink.bytes;
}

const manifest = {'format': 'kancil-backup', 'version': 1};

Note note(String id, String title, DateTime updated, {List<Block>? blocks}) =>
    Note(
      id: id,
      title: title,
      created: DateTime(2026),
      updated: updated,
      blocks: blocks ?? [TextBlock(text: '$title text')],
    );

Note todo(String id, List<(String, bool)> tasks, DateTime updated) => Note(
  id: id,
  title: 'To do',
  pinned: Note.todoPin,
  created: DateTime(2026),
  updated: updated,
  blocks: [
    ChecklistBlock(
      items: [for (final (t, c) in tasks) ChecklistItem(text: t, checked: c)],
    ),
  ],
);

List<(String, bool)> tasksIn(MemoryNoteStore store) {
  final todos = store.files.values
      .map((s) => jsonDecode(s) as Map<String, dynamic>)
      .where((j) => j['pinned'] == 'todo')
      .toList();
  expect(todos, hasLength(1), reason: 'exactly one To do list');
  final list = (todos.single['blocks'] as List).first as Map;
  return [
    for (final i in list['items'] as List)
      (i['text'] as String, i['checked'] as bool),
  ];
}

Uint8List picture(int seed, [int length = 2000]) =>
    Uint8List.fromList(List.generate(length, (i) => (i * seed) % 256));

/// A phone with two notes, one with two pictures, and a To do list.
Future<MemoryNoteStore> fullPhone() async {
  final store = MemoryNoteStore();
  final a = await store.saveImage(picture(3), extension: 'jpg');
  final b = await store.saveImage(picture(5), extension: 'png');
  await store.save(
    note(
      '20261221-100000-aaaaaa',
      'Trip to Yogyakarta',
      DateTime(2026, 12, 21),
      blocks: [
        TextBlock(text: 'Borobudur at sunrise'),
        ImageBlock(
          images: [
            ImageItem(file: a, width: 4, height: 3),
            ImageItem(file: b),
          ],
          caption: 'Prambanan',
        ),
        TableBlock(
          rows: [
            ['Day', 'Plan'],
            ['Sat', 'Kotagede'],
          ],
        ),
      ],
    ),
  );
  await store.save(
    note('20261220-100000-bbbbbb', 'Groceries', DateTime(2026, 12, 20)),
  );
  await store.save(
    todo('20261201-100000-tttttt', [
      ('Buy palm sugar', false),
      ('Call Ibu', true),
    ], DateTime(2026, 12, 19)),
  );
  return store;
}

void main() {
  group('writing a backup', () {
    test('holds the notes folder as it is on the phone', () async {
      final phone = await fullPhone();
      final zip = await ZipReader.open(MemoryZipSource(await backupOf(phone)));
      final names = zip.entries.keys.toSet();
      expect(names, {
        'kancil-backup.json',
        'notes/20261221-100000-aaaaaa.json',
        'notes/20261220-100000-bbbbbb.json',
        'notes/20261201-100000-tttttt.json',
        ...phone.images.keys.map((f) => 'notes/$f'),
      });
      // Note files are byte for byte what the phone keeps.
      for (final MapEntry(:key, :value) in phone.files.entries) {
        final entry = zip.entries['notes/$key.json']!;
        expect(utf8.decode(await zip.read(entry)), value);
      }
      for (final MapEntry(:key, :value) in phone.images.entries) {
        expect(await zip.read(zip.entries['notes/$key']!), value);
      }
      final m = jsonDecode(
        utf8.decode(await zip.read(zip.entries['kancil-backup.json']!)),
      );
      expect(m['format'], 'kancil-backup');
      expect(m['version'], 1);
      expect(m['created'], '2026-12-22T11:20:00.000Z');
      expect(m['notes'], 2, reason: 'the To do list is not a note');
      expect(m['pictures'], 2);
    });

    test('leaves out pictures that are gone and ones no note shows', () async {
      final phone = await fullPhone();
      final gone = phone.images.keys.first;
      phone.images.remove(gone);
      phone.images['images/unused-1.jpg'] = picture(9);
      final zip = await ZipReader.open(MemoryZipSource(await backupOf(phone)));
      expect(zip.entries.keys, isNot(contains('notes/$gone')));
      expect(zip.entries.keys, isNot(contains('notes/images/unused-1.jpg')));
    });

    test('an empty phone makes a backup with no notes', () async {
      final backup = await open(await backupOf(MemoryNoteStore()));
      expect(backup.notes, isEmpty);
      expect(backup.contents.notes, 0);
      expect(backup.contents.todoTasks, isNull);
    });

    test('a note from a newer Kancil keeps its version', () async {
      final phone = MemoryNoteStore();
      phone.files['new'] = jsonEncode({
        'version': 2,
        'title': 'From the future',
        'blocks': [],
      });
      final zip = await ZipReader.open(MemoryZipSource(await backupOf(phone)));
      final json = jsonDecode(
        utf8.decode(await zip.read(zip.entries['notes/new.json']!)),
      );
      expect(json['version'], 2);
    });

    test('describes what it will hold, with its size', () async {
      final phone = await fullPhone();
      final contents = await describeStore(phone);
      expect(contents.notes, 2);
      expect(contents.pictures, 2);
      expect(contents.todoTasks, 2);
      final size = (await backupOf(phone)).length;
      // Close to the file's size: the zip only adds headers.
      expect(contents.bytes, lessThanOrEqualTo(size));
      expect(contents.bytes, greaterThan(size - 2000));
    });

    test('the file name has the date', () {
      expect(
        backupFileName(DateTime(2026, 3, 4)),
        'kancil-backup-2026-03-04.kancil',
      );
    });
  });

  group('restoring on an empty phone', () {
    test('brings back every note, picture and the To do list', () async {
      final phone = await fullPhone();
      final newPhone = MemoryNoteStore();
      final backup = await open(await backupOf(phone));
      expect(backup.created, created.toLocal());
      expect(backup.contents.notes, 2);
      expect(backup.contents.pictures, 2);
      expect(backup.contents.todoTasks, 2);

      final result = await restoreBackup(newPhone, backup);
      expect(result.added, 2);
      expect(result.updated, 0);
      expect(result.alreadyHere, 0);
      expect(result.todoRestored, isTrue);
      expect(result.missingPictures, 0);
      // Every file is the same, byte for byte.
      expect(newPhone.files, phone.files);
      expect(newPhone.images.keys, unorderedEquals(phone.images.keys));
      for (final f in phone.images.keys) {
        expect(newPhone.images[f], phone.images[f]);
      }
    });

    test('keeps fields and blocks this version does not know', () async {
      final phone = MemoryNoteStore();
      final source = {
        'version': 1,
        'title': 'Odd',
        'colour': 'teal',
        'created': '2026-01-01T00:00:00.000Z',
        'updated': '2026-01-02T00:00:00.000Z',
        'blocks': [
          {
            'type': 'drawing',
            'strokes': [1, 2, 3],
          },
          {'type': 'text', 'text': 'Hi', 'font': 'serif'},
        ],
      };
      phone.files['odd'] = jsonEncode(source);
      final newPhone = MemoryNoteStore();
      await restoreBackup(newPhone, await open(await backupOf(phone)));
      final restored = jsonDecode(newPhone.files['odd']!);
      expect(restored['colour'], 'teal');
      expect(restored['blocks'][0], {
        'type': 'drawing',
        'strokes': [1, 2, 3],
      });
      expect(restored['blocks'][1]['font'], 'serif');
    });

    test('restoring twice changes nothing more', () async {
      final bytes = await backupOf(await fullPhone());
      final newPhone = MemoryNoteStore();
      await restoreBackup(newPhone, await open(bytes));
      final files = Map.of(newPhone.files);
      final images = Map.of(newPhone.images);
      final again = await restoreBackup(newPhone, await open(bytes));
      expect(again.restored, 0);
      expect(again.alreadyHere, 2);
      expect(again.todoRestored, isFalse);
      expect(again.tasksAdded, 0);
      expect(newPhone.files, files);
      expect(newPhone.images, images);
    });
  });

  group('restoring next to notes already on the phone', () {
    test('keeps whichever copy of a note was changed last', () async {
      final old = MemoryNoteStore();
      await old.save(note('a', 'A from backup', DateTime(2026, 12, 10)));
      await old.save(note('b', 'B from backup', DateTime(2026, 12, 1)));
      await old.save(note('c', 'C same', DateTime(2026, 12, 5)));
      await old.save(note('d', 'D only in backup', DateTime(2026, 12, 5)));
      final bytes = await backupOf(old);

      final phone = MemoryNoteStore();
      await phone.save(note('a', 'A on phone', DateTime(2026, 12, 2)));
      await phone.save(note('b', 'B on phone', DateTime(2026, 12, 20)));
      await phone.save(note('c', 'C same', DateTime(2026, 12, 5)));
      await phone.save(note('e', 'E only on phone', DateTime(2026, 12, 5)));

      final result = await restoreBackup(phone, await open(bytes));
      expect(result.added, 1);
      expect(result.updated, 1);
      expect(result.alreadyHere, 2);
      String title(String id) => (jsonDecode(phone.files[id]!))['title'];
      expect(title('a'), 'A from backup', reason: 'backup is newer');
      expect(title('b'), 'B on phone', reason: 'phone is newer');
      expect(title('c'), 'C same');
      expect(title('d'), 'D only in backup');
      expect(title('e'), 'E only on phone', reason: 'nothing is deleted');
    });

    test('adds the backup’s tasks to the phone’s To do list', () async {
      final old = MemoryNoteStore();
      await old.save(
        todo('old-todo', [
          ('Buy palm sugar', false),
          ('Return library books', false),
          ('Call Ibu', true),
          ('   ', false),
        ], DateTime(2026, 12, 1)),
      );
      final phone = MemoryNoteStore();
      await phone.save(
        todo('new-todo', [
          ('Water the plants', false),
          ('Buy palm sugar ', true),
          ('', false),
        ], DateTime(2026, 12, 20)),
      );
      final result = await restoreBackup(
        phone,
        await open(await backupOf(old)),
        now: DateTime(2026, 12, 22),
      );
      expect(result.tasksAdded, 2);
      expect(result.todoRestored, isFalse);
      expect(result.restored, 0, reason: 'the To do list is not a note');
      expect(tasksIn(phone), [
        ('Water the plants', false),
        ('Buy palm sugar ', true),
        ('Return library books', false),
        ('Call Ibu', true),
      ]);
      expect(phone.files.keys, ['new-todo']);
      final saved = jsonDecode(phone.files['new-todo']!);
      expect(
        DateTime.parse(saved['updated'])
            .isAtSameMomentAs(DateTime(2026, 12, 22)),
        isTrue,
      );
    });

    test('with every task already on the list, it is left alone', () async {
      final old = MemoryNoteStore();
      await old.save(todo('old', [('Buy palm sugar', false)], DateTime(2026)));
      final phone = MemoryNoteStore();
      await phone.save(
        todo('new', [('Buy palm sugar', true)], DateTime(2026, 12, 20)),
      );
      final before = phone.files['new'];
      final result = await restoreBackup(
        phone,
        await open(await backupOf(old)),
      );
      expect(result.tasksAdded, 0);
      expect(phone.files['new'], before);
    });

    test('an empty To do list on the phone takes the tasks', () async {
      final old = MemoryNoteStore();
      await old.save(todo('old', [('Buy palm sugar', false)], DateTime(2026)));
      final phone = MemoryNoteStore();
      await phone.save(todo('new', [], DateTime(2026, 12, 20)));
      await restoreBackup(phone, await open(await backupOf(old)));
      expect(tasksIn(phone), [('Buy palm sugar', false)]);
    });

    test(
      'tasks removed from the same list since the backup come back',
      () async {
        // Backed up with three tasks; since then, one was ticked and cleared,
        // one deleted, and a new one added, which makes the phone's copy newer.
        final old = MemoryNoteStore();
        await old.save(
          todo('t', [
            ('Buy palm sugar', false),
            ('Call Ibu', false),
            ('Return library books', true),
          ], DateTime(2026, 12, 1)),
        );
        final bytes = await backupOf(old);
        final phone = MemoryNoteStore();
        await phone.save(
          todo('t', [
            ('Buy palm sugar', true),
            ('Water the plants', false),
          ], DateTime(2026, 12, 20)),
        );
        final result = await restoreBackup(phone, await open(bytes));
        expect(result.tasksAdded, 2);
        expect(result.todoRestored, isFalse);
        expect(tasksIn(phone), [
          ('Buy palm sugar', true),
          ('Water the plants', false),
          ('Call Ibu', false),
          ('Return library books', true),
        ]);
      },
    );

    test('a newer copy of the same list adds its tasks too', () async {
      final old = MemoryNoteStore();
      await old.save(
        todo('t', [('Newer task', false)], DateTime(2026, 12, 21)),
      );
      final phone = MemoryNoteStore();
      await phone.save(
        todo('t', [('Older task', false)], DateTime(2026, 12, 1)),
      );
      final result = await restoreBackup(
        phone,
        await open(await backupOf(old)),
      );
      expect(result.todoRestored, isFalse);
      expect(result.tasksAdded, 1);
      expect(tasksIn(phone), [('Older task', false), ('Newer task', false)]);
    });

    test('a picture already on the phone is not written again', () async {
      final old = await fullPhone();
      final bytes = await backupOf(old);
      final phone = MemoryNoteStore();
      final file = old.images.keys.first;
      final mine = picture(11);
      phone.images[file] = mine;
      await restoreBackup(phone, await open(bytes));
      expect(identical(phone.images[file], mine), isTrue);
    });
  });

  group('files that are not quite right', () {
    Future<void> expectProblem(Uint8List bytes, BackupProblem problem) async {
      await expectLater(
        open(bytes),
        throwsA(
          isA<BackupException>().having((e) => e.problem, 'problem', problem),
        ),
      );
    }

    test('a zip without kancil-backup.json is not a backup', () async {
      await expectProblem(
        await zipOf({'notes/a.json': '{"title": "x"}'}),
        BackupProblem.notABackup,
      );
    });

    test('a kancil-backup.json of another kind is not a backup', () async {
      await expectProblem(
        await zipOf({
          'kancil-backup.json': {'format': 'other', 'version': 1},
        }),
        BackupProblem.notABackup,
      );
      await expectProblem(
        await zipOf({'kancil-backup.json': 'not json'}),
        BackupProblem.notABackup,
      );
      await expectProblem(
        await zipOf({
          'kancil-backup.json': {'format': 'kancil-backup'},
        }),
        BackupProblem.notABackup,
      );
    });

    test('a backup from a newer layout asks for an update', () async {
      await expectProblem(
        await zipOf({
          'kancil-backup.json': {'format': 'kancil-backup', 'version': 2},
        }),
        BackupProblem.newerVersion,
      );
    });

    test('a note from a newer Kancil asks for an update', () async {
      final phone = MemoryNoteStore();
      await phone.save(note('a', 'A', DateTime(2026)));
      phone.files['b'] = jsonEncode({'version': 2, 'title': 'B'});
      await expectProblem(await backupOf(phone), BackupProblem.newerVersion);
    });

    test('damaged notes are skipped and counted', () async {
      final backup = await open(
        await zipOf({
          'kancil-backup.json': manifest,
          'notes/good.json': '{"title": "Good"}',
          'notes/broken.json': '{oops',
          'notes/list.json': '[1, 2]',
          'notes/readme.txt': 'not a note',
        }),
      );
      expect(backup.notes.map((n) => n.id), ['good']);
      expect(backup.unreadableNotes, 2);
      final phone = MemoryNoteStore();
      final result = await restoreBackup(phone, backup);
      expect(result.added, 1);
      expect(result.unreadableNotes, 2);
    });

    test('names that climb out of the notes folder are ignored', () async {
      final backup = await open(
        await zipOf({
          'kancil-backup.json': manifest,
          'notes/../evil.json': '{"title": "Evil"}',
          'notes/sub/deep.json': '{"title": "Deep"}',
          'notes/ok.json': {
            'title': 'Ok',
            'blocks': [
              {
                'type': 'image',
                'images': [
                  {'file': 'images/../../escape.jpg'},
                  {'file': 'images/fine.jpg'},
                ],
              },
            ],
          },
          'notes/images/../../escape.jpg': [1, 2, 3],
          'notes/images/fine.jpg': [4, 5, 6],
        }),
      );
      expect(backup.notes.map((n) => n.id), ['ok']);
      final phone = MemoryNoteStore();
      await restoreBackup(phone, backup);
      expect(phone.files.keys, ['ok']);
      expect(phone.images.keys, ['images/fine.jpg']);
    });

    test('a damaged picture is skipped; its note still comes back', () async {
      final old = await fullPhone();
      final bytes = await backupOf(old);
      // Change one byte inside the first picture's data.
      final first = old.images.keys.first;
      final zip = await ZipReader.open(MemoryZipSource(bytes));
      final entry = zip.entries['notes/$first']!;
      final at = entry.localOffset + 30 + utf8.encode('notes/$first').length;
      bytes[at + 10] ^= 0xFF;

      final phone = MemoryNoteStore();
      final result = await restoreBackup(phone, await open(bytes));
      expect(result.added, 2);
      expect(result.missingPictures, 1);
      expect(phone.images.keys, isNot(contains(first)));
      expect(phone.images, hasLength(1));
    });

    test('a picture missing from the backup is counted', () async {
      final backup = await open(
        await zipOf({
          'kancil-backup.json': manifest,
          'notes/a.json': {
            'title': 'A',
            'blocks': [
              {
                'type': 'image',
                'images': [
                  {'file': 'images/gone.jpg'},
                ],
              },
            ],
          },
        }),
      );
      expect(backup.contents.pictures, 0);
      final result = await restoreBackup(MemoryNoteStore(), backup);
      expect(result.added, 1);
      expect(result.missingPictures, 1);
    });

    test('a backup zipped again inside a folder still opens', () async {
      final phone = await fullPhone();
      final original = await ZipReader.open(
        MemoryZipSource(await backupOf(phone)),
      );
      final files = <String, Object>{};
      for (final MapEntry(:key, :value) in original.entries.entries) {
        files['My backup/$key'] = await original.read(value);
      }
      final newPhone = MemoryNoteStore();
      final result = await restoreBackup(
        newPhone,
        await open(await zipOf(files)),
      );
      expect(result.added, 2);
      expect(newPhone.files, phone.files);
      expect(newPhone.images.keys, unorderedEquals(phone.images.keys));
    });
  });

  group('sharing one note', () {
    const tripId = '20261221-100000-aaaaaa';

    Future<Uint8List> sharedFileOf(NoteStore store, String id) async {
      final sink = MemoryZipSink();
      final note = (await store.load(id))!;
      await writeSharedNote(store, note, ZipWriter(sink), now: created);
      return sink.bytes;
    }

    test('holds the note and its pictures, and nothing else', () async {
      final phone = await fullPhone();
      final bytes = await sharedFileOf(phone, tripId);
      final zip = await ZipReader.open(MemoryZipSource(bytes));
      expect(zip.entries.keys.toSet(), {
        'kancil-backup.json',
        'notes/$tripId.json',
        ...phone.images.keys.map((f) => 'notes/$f'),
      });
      expect(
        utf8.decode(await zip.read(zip.entries['notes/$tripId.json']!)),
        phone.files[tripId],
        reason: 'the note file is byte for byte what the phone keeps',
      );
      final manifest = jsonDecode(
        utf8.decode(await zip.read(zip.entries[manifestName]!)),
      ) as Map;
      expect(manifest['format'], 'kancil-note');
      expect(manifest['version'], 1);
      expect(manifest['pictures'], 2);

      final backup = await open(bytes);
      expect(backup.isSharedNote, isTrue);
      expect(backup.notes.single.title, 'Trip to Yogyakarta');
      expect(backup.todo, isNull);
      expect(backup.contents.pictures, 2);
    });

    test('a backup is not a shared note', () async {
      final backup = await open(await backupOf(await fullPhone()));
      expect(backup.isSharedNote, isFalse);
    });

    test('is added as a new note, with its pictures', () async {
      final bytes = await sharedFileOf(await fullPhone(), tripId);
      final friend = MemoryNoteStore();
      final now = DateTime(2026, 12, 23, 9);
      final result = await restoreBackup(friend, await open(bytes), now: now);

      expect(result.added, 1);
      expect(result.missingPictures, 0);
      final added = result.sharedNote!;
      expect(added.id, isNot(tripId));
      expect(friend.files.keys, [added.id]);
      final saved = (await friend.load(added.id))!;
      expect(saved.title, 'Trip to Yogyakarta');
      expect(saved.updated, now, reason: 'it comes first in the list');
      expect(saved.blocks.map((b) => b.type), ['text', 'image', 'table']);
      expect((saved.blocks[1] as ImageBlock).caption, 'Prambanan');
      expect(friend.images, hasLength(2));
      for (final file in saved.imageFiles) {
        expect(friend.images[file], isNotNull);
      }
    });

    test('never replaces a note on the phone, even its own', () async {
      final phone = await fullPhone();
      final before = phone.files[tripId];
      final bytes = await sharedFileOf(phone, tripId);
      await restoreBackup(phone, await open(bytes));
      await restoreBackup(phone, await open(bytes));
      expect(phone.files[tripId], before);
      final trips = phone.files.values.where(
        (f) => f.contains('Trip to Yogyakarta'),
      );
      expect(trips, hasLength(3), reason: 'the original and two copies');
      expect(phone.images, hasLength(2), reason: 'the pictures are shared');
    });

    test('says when a picture is missing from the file', () async {
      final phone = await fullPhone();
      phone.images.remove(phone.images.keys.first);
      final bytes = await sharedFileOf(phone, tripId);
      final result = await restoreBackup(MemoryNoteStore(), await open(bytes));
      expect(result.added, 1);
      expect(result.missingPictures, 1);
    });

    test('the file is named after the note', () {
      Note titled(String title) => Note(
        id: 'x',
        title: title,
        blocks: [TextBlock(text: 'Body')],
      );
      expect(
        sharedNoteFileName(titled('Trip to Yogyakarta')),
        'Trip to Yogyakarta.kancil',
      );
      expect(sharedNoteFileName(titled('A/B: "plans"?')), 'A B plans.kancil');
      expect(sharedNoteFileName(titled('..hidden')), 'hidden.kancil');
      expect(
        sharedNoteFileName(titled('')),
        'Body.kancil',
        reason: 'the first line stands in for a missing title',
      );
      expect(sharedNoteFileName(Note(id: 'x')), 'Untitled.kancil');
      expect(sharedNoteFileName(titled('?')), 'Note.kancil');
      expect(sharedNoteFileName(titled('x' * 100)), '${'x' * 60}.kancil');
    });
  });
}
