// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:convert';
import 'dart:typed_data';

import '../models/note.dart';

/// Where notes are kept. Each note is one JSON document.
abstract class NoteStore {
  /// All notes, most recently changed first.
  Future<List<Note>> listNotes();

  Future<Note?> load(String id);

  Future<void> save(Note note);

  Future<void> delete(String id);

  /// Human-readable description of where notes are kept.
  String get location;

  /// Keeps a picture for an image block and returns its file name, such as
  /// `images/20261221-183005-mf2k3a.jpg`.
  Future<String> saveImage(Uint8List bytes, {String extension = 'jpg'});

  /// The bytes of a picture saved with [saveImage], or null if it is gone.
  Future<Uint8List?> loadImage(String file);

  /// Keeps [bytes] as the picture called [file], when restoring a backup,
  /// so that notes that mention it find it. Does nothing if [file] isn't a
  /// name this app could have made ([isImageFile]), or if a picture with
  /// that name is already kept: names are unique, so it is the same one.
  Future<void> restoreImage(String file, Uint8List bytes);

  /// The size in bytes of a picture saved with [saveImage], or null if it
  /// is gone.
  Future<int?> imageSize(String file);

  /// Removes pictures that no saved note mentions any more, for example
  /// after an image block or a whole note was deleted.
  ///
  /// A picture is kept if its name appears anywhere in a note's file, even
  /// a damaged one, so nothing is lost by mistake.
  Future<void> removeUnusedImages();
}

/// A new file name for a picture.
String newImageFile(String extension) {
  final ext = RegExp(r'^[a-z0-9]{1,5}$').hasMatch(extension.toLowerCase())
      ? extension.toLowerCase()
      : 'jpg';
  return 'images/${newNoteId()}.$ext';
}

/// Whether [file] is a picture name this app could have made. Anything else
/// (for example one that climbs out of the notes folder) is ignored.
bool isImageFile(String file) =>
    RegExp(r'^images/[A-Za-z0-9_-]+\.[a-z0-9]{1,5}$').hasMatch(file);

/// Whether any of the note files in [sources] mentions [file].
bool mentionsImage(Iterable<String> sources, String file) =>
    sources.any((s) => s.contains(file));

/// Shared JSON encoding so every store writes the same readable files.
const noteJsonEncoder = JsonEncoder.withIndent('  ');

String encodeNote(Note note) => '${noteJsonEncoder.convert(note.toJson())}\n';

Note? decodeNote(String id, String source) {
  try {
    final json = jsonDecode(source);
    if (json is Map<String, dynamic>) return Note.fromJson(id, json);
  } catch (_) {
    // A damaged file is skipped, so that one bad note never hides the
    // others. Note.fromJson ignores fields of the wrong type, so this is
    // mostly for JSON that does not parse.
  }
  return null;
}

List<Note> sortByUpdated(Iterable<Note> notes) =>
    notes.toList()..sort((a, b) => b.updated.compareTo(a.updated));

/// Whether [a] comes before [b] in the notes list: pinned notes first,
/// then the most recently changed.
int compareInList(Note a, Note b) {
  if (a.isPinnedToTop != b.isPinnedToTop) return a.isPinnedToTop ? -1 : 1;
  return b.updated.compareTo(a.updated);
}

/// [notes] in the order of the notes list. See [compareInList].
List<Note> inListOrder(Iterable<Note> notes) =>
    notes.toList()..sort(compareInList);

/// Where [note] goes in [notes], which are in list order.
int listPlaceFor(Note note, List<Note> notes) {
  final i = notes.indexWhere((n) => compareInList(note, n) <= 0);
  return i < 0 ? notes.length : i;
}
