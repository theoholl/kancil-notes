// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/note.dart';
import 'note_store.dart';

/// Keeps notes in the browser's local storage, for the web build.
///
/// Each note is stored under `kancil.note.<id>` with exactly the JSON that
/// the Android app writes to its files. Pictures are kept as base64 under
/// `kancil.image.<file>`.
class LocalStorageNoteStore implements NoteStore {
  LocalStorageNoteStore(this._prefs);

  static Future<LocalStorageNoteStore> open() async =>
      LocalStorageNoteStore(await SharedPreferences.getInstance());

  static const _prefix = 'kancil.note.';
  static const _imagePrefix = 'kancil.image.';
  final SharedPreferences _prefs;

  @override
  String get location => 'browser storage';

  @override
  Future<List<Note>> listNotes() async {
    final notes = <Note>[];
    for (final key in _prefs.getKeys()) {
      if (!key.startsWith(_prefix)) continue;
      final source = _prefs.getString(key);
      if (source == null) continue;
      final note = decodeNote(key.substring(_prefix.length), source);
      if (note != null) notes.add(note);
    }
    return sortByUpdated(notes);
  }

  @override
  Future<Note?> load(String id) async {
    final source = _prefs.getString('$_prefix$id');
    return source == null ? null : decodeNote(id, source);
  }

  @override
  Future<void> save(Note note) =>
      _prefs.setString('$_prefix${note.id}', encodeNote(note));

  @override
  Future<void> delete(String id) => _prefs.remove('$_prefix$id');

  @override
  Future<String> saveImage(Uint8List bytes, {String extension = 'jpg'}) async {
    final file = newImageFile(extension);
    await _prefs.setString('$_imagePrefix$file', base64Encode(bytes));
    return file;
  }

  @override
  Future<Uint8List?> loadImage(String file) async {
    final source = _prefs.getString('$_imagePrefix$file');
    if (source == null) return null;
    try {
      return base64Decode(source);
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> restoreImage(String file, Uint8List bytes) async {
    if (!isImageFile(file) || _prefs.containsKey('$_imagePrefix$file')) return;
    await _prefs.setString('$_imagePrefix$file', base64Encode(bytes));
  }

  @override
  Future<int?> imageSize(String file) async => (await loadImage(file))?.length;

  @override
  Future<void> removeUnusedImages() async {
    final keys = _prefs.getKeys();
    final sources = [
      for (final key in keys)
        if (key.startsWith(_prefix)) _prefs.getString(key) ?? '',
    ];
    for (final key in keys) {
      if (!key.startsWith(_imagePrefix)) continue;
      if (!mentionsImage(sources, key.substring(_imagePrefix.length))) {
        await _prefs.remove(key);
      }
    }
  }
}
