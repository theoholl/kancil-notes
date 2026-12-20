import 'dart:io';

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

    final notes = await store.listNotes();
    expect(notes.map((n) => n.id), ['new', 'old']);
  });

  test('delete removes the file', () async {
    await store.save(Note(id: 'gone', title: 'x'));
    await store.delete('gone');
    await store.delete('never-existed');
    expect(await store.load('gone'), isNull);
  });
}
