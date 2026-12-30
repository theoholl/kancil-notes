// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/models/block.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/storage/file_note_store.dart';

void main() {
  late Directory dir;
  late FileNoteStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('kancil_test');
    store = FileNoteStore(Directory('${dir.path}/notes'));
  });

  tearDown(() => dir.delete(recursive: true));

  test('lists nothing before the folder exists', () async {
    expect(await store.listNotes(), isEmpty);
  });

  test('saves one readable JSON file per note', () async {
    final note = Note(
      id: 'abc',
      title: 'Hello',
      blocks: [TextBlock(text: 'World')],
    );
    await store.save(note);

    final file = File('${dir.path}/notes/abc.json');
    expect(file.existsSync(), isTrue);
    final text = file.readAsStringSync();
    expect(text, contains('"title": "Hello"'));
    expect(text, contains('"text": "World"'));
    expect(
      Directory('${dir.path}/notes').listSync().length,
      1,
      reason: 'no temp file left',
    );

    final loaded = await store.load('abc');
    expect((loaded!.blocks.single as TextBlock).text, 'World');
  });

  test('lists most recently updated first and skips damaged files', () async {
    await store.save(Note(id: 'old', title: 'Old', updated: DateTime(2020)));
    await store.save(Note(id: 'new', title: 'New', updated: DateTime(2026)));
    File('${dir.path}/notes/broken.json').writeAsStringSync('{oops');
    File('${dir.path}/notes/readme.txt').writeAsStringSync('not a note');
    // Valid JSON, but a title of the wrong type: still listed.
    File('${dir.path}/notes/odd.json')
        .writeAsStringSync('{"title": 5, "updated": "2010-01-01T00:00:00Z"}');

    final notes = await store.listNotes();
    expect(notes.map((n) => n.id), ['new', 'old', 'odd']);
  });

  test('a file that is not text hides no other note', () async {
    await store.save(Note(id: 'fine', title: 'Fine'));
    // Not UTF-8, as a damaged file might be.
    File('${dir.path}/notes/garbled.json').writeAsBytesSync([0xff, 0xfe, 0]);

    final notes = await store.listNotes();
    expect(notes.map((n) => n.id), ['fine']);
    expect(await store.load('garbled'), isNull);
  });

  test('keeps every picture while a note can\'t be read', () async {
    final file = await store.saveImage(Uint8List.fromList([1, 2, 3]));
    File('${dir.path}/notes/garbled.json').writeAsBytesSync([0xff, 0xfe, 0]);

    await store.removeUnusedImages();
    expect(await store.loadImage(file), isNotNull);
  });

  test('saves that overlap each write their own temporary file', () async {
    final note = Note(id: 'busy', title: 'One');
    final first = store.save(note);
    note.title = 'Two';
    final second = store.save(note);
    await Future.wait([first, second]);
    expect((await store.load('busy'))!.title, 'Two');
    final leftovers = dir
        .listSync(recursive: true)
        .where((e) => e.path.endsWith('.tmp'));
    expect(leftovers, isEmpty);
  });

  test('delete removes the file', () async {
    await store.save(Note(id: 'gone', title: 'x'));
    await store.delete('gone');
    await store.delete('never-existed');
    expect(await store.load('gone'), isNull);
  });
}
