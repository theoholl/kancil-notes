// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:typed_data';

import 'package:kancil/models/note.dart';
import 'package:kancil/storage/note_store.dart';

/// Keeps notes in memory only. Used by tests.
class MemoryNoteStore implements NoteStore {
  final Map<String, String> files = {};
  final Map<String, Uint8List> images = {};

  @override
  String get location => 'memory';

  @override
  Future<List<Note>> listNotes() async => sortByUpdated(
    files.entries.map((e) => decodeNote(e.key, e.value)).whereType<Note>(),
  );

  @override
  Future<Note?> load(String id) async {
    final source = files[id];
    return source == null ? null : decodeNote(id, source);
  }

  @override
  Future<void> save(Note note) async => files[note.id] = encodeNote(note);

  @override
  Future<void> delete(String id) async => files.remove(id);

  @override
  Future<String> saveImage(Uint8List bytes, {String extension = 'jpg'}) async {
    final file = newImageFile(extension);
    images[file] = bytes;
    return file;
  }

  @override
  Future<Uint8List?> loadImage(String file) async => images[file];

  @override
  Future<void> restoreImage(String file, Uint8List bytes) async {
    if (isImageFile(file)) images.putIfAbsent(file, () => bytes);
  }

  @override
  Future<int?> imageSize(String file) async => images[file]?.length;

  @override
  Future<void> removeUnusedImages() async =>
      images.removeWhere((file, _) => !mentionsImage(files.values, file));
}
