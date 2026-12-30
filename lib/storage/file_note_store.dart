// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import '../models/note.dart';
import 'note_store.dart';

/// Saves each note as `<id>.json` in a folder on the device.
class FileNoteStore implements NoteStore {
  FileNoteStore(this.directory);

  /// Uses a `notes` folder inside the app's documents folder.
  static Future<FileNoteStore> inAppDocuments() async {
    final docs = await getApplicationDocumentsDirectory();
    return FileNoteStore(
      Directory('${docs.path}${Platform.pathSeparator}notes'),
    );
  }

  final Directory directory;

  /// Numbers temporary files, so that each write has its own.
  static int _tempCount = 0;

  @override
  String get location => directory.path;

  File _file(String id) =>
      File('${directory.path}${Platform.pathSeparator}$id.json');

  @override
  Future<List<Note>> listNotes() async {
    if (!await directory.exists()) return [];
    final notes = <Note>[];
    await for (final entity in directory.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      final name = entity.uri.pathSegments.last;
      final id = name.substring(0, name.length - '.json'.length);
      final note = await _read(id, entity);
      if (note != null) notes.add(note);
    }
    return sortByUpdated(notes);
  }

  @override
  Future<Note?> load(String id) async {
    final file = _file(id);
    if (!await file.exists()) return null;
    return _read(id, file);
  }

  /// Reads one note, or null if its file is damaged or has just gone, so
  /// one bad file never hides the other notes.
  Future<Note?> _read(String id, File file) async {
    try {
      return decodeNote(id, await file.readAsString());
    } on FileSystemException {
      return null;
    }
  }

  /// Writes to a temporary file first so a crash never leaves half a file.
  /// Each write has its own, so two writes never share one.
  Future<void> _writeAtomically(File target, List<int> bytes) async {
    final temp = File('${target.path}.${_tempCount++}.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(target.path);
  }

  @override
  Future<void> save(Note note) async {
    await directory.create(recursive: true);
    await _writeAtomically(_file(note.id), utf8.encode(encodeNote(note)));
  }

  @override
  Future<void> delete(String id) async {
    final file = _file(id);
    if (await file.exists()) await file.delete();
  }

  /// Pictures live in an `images` folder inside the notes folder.
  Directory get _imageDirectory =>
      Directory('${directory.path}${Platform.pathSeparator}images');

  File _imageFile(String file) => File(
    '${directory.path}${Platform.pathSeparator}'
    '${file.replaceAll('/', Platform.pathSeparator)}',
  );

  @override
  Future<String> saveImage(Uint8List bytes, {String extension = 'jpg'}) async {
    await _imageDirectory.create(recursive: true);
    final file = newImageFile(extension);
    await _writeAtomically(_imageFile(file), bytes);
    return file;
  }

  @override
  Future<Uint8List?> loadImage(String file) async {
    if (!isImageFile(file)) return null;
    final f = _imageFile(file);
    if (!await f.exists()) return null;
    return f.readAsBytes();
  }

  @override
  Future<void> restoreImage(String file, Uint8List bytes) async {
    if (!isImageFile(file)) return;
    final target = _imageFile(file);
    if (await target.exists()) return;
    await _imageDirectory.create(recursive: true);
    await _writeAtomically(target, bytes);
  }

  @override
  Future<int?> imageSize(String file) async {
    if (!isImageFile(file)) return null;
    final f = _imageFile(file);
    return await f.exists() ? f.length() : null;
  }

  @override
  Future<void> removeUnusedImages() async {
    if (!await _imageDirectory.exists()) return;
    final sources = <String>[];
    await for (final entity in directory.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      try {
        sources.add(await entity.readAsString());
      } on FileSystemException {
        // A note that can't be read may still use any picture: keep them all.
        return;
      }
    }
    await for (final entity in _imageDirectory.list()) {
      if (entity is! File) continue;
      final file = 'images/${entity.uri.pathSegments.last}';
      if (!mentionsImage(sources, file)) await entity.delete();
    }
  }
}
