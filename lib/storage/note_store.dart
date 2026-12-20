import 'dart:convert';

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
}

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
}
