import 'package:shared_preferences/shared_preferences.dart';

import '../models/note.dart';
import 'note_store.dart';

/// Keeps notes in the browser's local storage, for the web build.
///
/// Each note is stored under `kancil.note.<id>` with exactly the JSON that
/// the Android app writes to its files.
class LocalStorageNoteStore implements NoteStore {
  LocalStorageNoteStore(this._prefs);

  static Future<LocalStorageNoteStore> open() async =>
      LocalStorageNoteStore(await SharedPreferences.getInstance());

  static const _prefix = 'kancil.note.';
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
}
