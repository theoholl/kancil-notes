// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/editing/note_editor.dart';
import 'package:kancil/models/block.dart';
import 'package:kancil/models/note.dart';

import 'support/memory_note_store.dart';

/// A store whose saves wait until the test lets them finish, or fail.
class SlowStore extends MemoryNoteStore {
  final List<Completer<void>> pending = [];
  final List<String> started = [];
  bool fail = false;

  @override
  Future<void> save(Note note) async {
    if (fail) throw StateError('disk full');
    started.add(note.title);
    final done = Completer<void>();
    pending.add(done);
    final title = note.title;
    await done.future;
    files[note.id] = '{"title": "$title"}';
  }
}

void main() {
  test('saves shortly after the last change', () async {
    final store = MemoryNoteStore();
    final editor = NoteEditor(
      store: store,
      note: Note(id: 'n'),
    );
    editor.setTitle('A');
    await Future<void>.delayed(NoteEditor.saveDelay ~/ 2);
    editor.setTitle('AB');
    await Future<void>.delayed(NoteEditor.saveDelay ~/ 2);
    expect(store.files, isEmpty);
    await Future<void>.delayed(NoteEditor.saveDelay);
    expect(store.files.keys, ['n']);
    editor.dispose();
  });

  test('runs saves one at a time, in order', () async {
    final store = SlowStore();
    final editor = NoteEditor(
      store: store,
      note: Note(id: 'n'),
    );
    editor.setTitle('first');
    final one = editor.flush();
    await pumpEventQueue();
    editor.setTitle('second');
    final two = editor.close();
    await pumpEventQueue();
    // The second save has not started while the first one runs.
    expect(store.started, ['first']);
    store.pending.single.complete();
    await pumpEventQueue();
    expect(store.started, ['first', 'second']);
    store.pending.last.complete();
    await Future.wait([one, two]);
    expect(store.files['n'], contains('second'));
  });

  test('keeps changes after a failed save, and says so', () async {
    final store = SlowStore()..fail = true;
    final errors = <Object>[];
    final editor = NoteEditor(
      store: store,
      note: Note(id: 'n'),
      onSaveError: errors.add,
    );
    editor.setTitle('kept');
    await editor.flush();
    expect(errors, hasLength(1));
    expect(store.files, isEmpty);

    store.fail = false;
    final retry = editor.flush();
    await pumpEventQueue();
    store.pending.single.complete();
    await retry;
    expect(store.files['n'], contains('kept'));
  });

  test('never saves a note from a newer Kancil', () async {
    final store = MemoryNoteStore();
    final note = Note(id: 'n', fileVersion: Note.formatVersion + 1);
    final editor = NoteEditor(store: store, note: note);
    expect(editor.canSave, isFalse);
    editor.setTitle('changed');
    await editor.close();
    expect(store.files, isEmpty);
  });

  test('does not keep a new note that stays blank', () async {
    final store = MemoryNoteStore();
    final note = Note(id: 'n', blocks: [TextBlock()]);
    final editor = NoteEditor(store: store, note: note, isNew: true);
    (note.blocks.single as TextBlock).text = 'x';
    editor.changed();
    await editor.flush();
    expect(store.files.keys, ['n']);
    (note.blocks.single as TextBlock).text = '';
    editor.changed();
    await editor.close();
    expect(store.files, isEmpty);
  });

  test('block changes notify listeners; edits inside a block do not', () {
    final editor = NoteEditor(
      store: MemoryNoteStore(),
      note: Note(id: 'n'),
    );
    var notified = 0;
    editor.addListener(() => notified++);
    final block = editor.insertBlock(TextBlock());
    editor.insertBlock(TextBlock(), 0);
    editor.moveBlock(0, 1);
    expect(notified, 3);
    editor.changed();
    expect(notified, 3);
    expect(editor.removeBlock(block), 0);
    expect(editor.removeBlock(block), -1);
    expect(notified, 4);
    editor.dispose();
  });
}
