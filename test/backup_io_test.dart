// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/backup/backup.dart';
import 'package:kancil/backup/zip.dart';
import 'package:kancil/backup/zip_io.dart';
import 'package:kancil/models/block.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/storage/file_note_store.dart';

/// Every file under [dir], by its path inside it.
Map<String, List<int>> filesIn(Directory dir) => {
  for (final f in dir.listSync(recursive: true).whereType<File>())
    f.path.substring(dir.path.length + 1): f.readAsBytesSync(),
};

void main() {
  late Directory tmp;

  setUp(() async => tmp = await Directory.systemTemp.createTemp('kancil_bk'));
  tearDown(() => tmp.delete(recursive: true));

  test('moving phones: the notes folder comes back byte for byte', () async {
    final oldPhone = FileNoteStore(Directory('${tmp.path}/old/notes'));
    final pictures = <String>[];
    for (var i = 0; i < 6; i++) {
      pictures.add(
        await oldPhone.saveImage(
          Uint8List.fromList(List.generate(400000, (j) => (j * (i + 3)) % 256)),
        ),
      );
    }
    for (var i = 0; i < 30; i++) {
      await oldPhone.save(
        Note(
          id: 'note-$i',
          title: 'Note $i',
          updated: DateTime(2026, 12, 1 + i % 20),
          blocks: [
            TextBlock(text: 'Line $i'),
            if (i < 6) ImageBlock(images: [ImageItem(file: pictures[i])]),
          ],
        ),
      );
    }
    await oldPhone.save(Note.quickTodo());

    final file = File('${tmp.path}/kancil-backup.kancil');
    final out = await file.open(mode: FileMode.write);
    await writeBackup(oldPhone, ZipWriter(FileZipSink(out)));
    await out.close();

    final newPhone = FileNoteStore(Directory('${tmp.path}/new/notes'));
    final input = await file.open();
    final backup = await Backup.read(
      await ZipReader.open(FileZipSource(input), inflate: inflateRaw),
    );
    final result = await restoreBackup(newPhone, backup);
    await input.close();

    expect(result.added, 30);
    expect(result.todoRestored, isTrue);
    expect(
      filesIn(newPhone.directory),
      filesIn(oldPhone.directory),
      reason: 'the same files with the same bytes',
    );
  });

  test('the file store restores a picture under its own name', () async {
    final store = FileNoteStore(Directory('${tmp.path}/notes'));
    await store.restoreImage('images/a-1.jpg', Uint8List.fromList([1, 2, 3]));
    expect(await store.loadImage('images/a-1.jpg'), [1, 2, 3]);
    expect(await store.imageSize('images/a-1.jpg'), 3);
    // Never replaced: names are unique, so it is the same picture.
    await store.restoreImage('images/a-1.jpg', Uint8List.fromList([9]));
    expect(await store.loadImage('images/a-1.jpg'), [1, 2, 3]);
    // Names the app could not have made are ignored.
    await store.restoreImage('images/../escape.jpg', Uint8List(1));
    await store.restoreImage('../escape.jpg', Uint8List(1));
    expect(File('${tmp.path}/escape.jpg').existsSync(), isFalse);
    expect(File('${tmp.path}/notes/escape.jpg').existsSync(), isFalse);
    expect(await store.imageSize('images/missing.jpg'), isNull);
    // No temporary files are left behind.
    expect(
      Directory('${tmp.path}/notes/images').listSync().map((f) => f.path),
      ['${tmp.path}/notes/images/a-1.jpg'],
    );
  });
}
