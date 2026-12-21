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
  } on FormatException {
    // A damaged file is skipped rather than crashing the app.
  }
  return null;
}

List<Note> sortByUpdated(Iterable<Note> notes) =>
    notes.toList()..sort((a, b) => b.updated.compareTo(a.updated));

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
  Future<void> removeUnusedImages() async =>
      images.removeWhere((file, _) => !mentionsImage(files.values, file));
}
