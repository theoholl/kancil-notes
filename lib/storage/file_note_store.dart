import 'dart:io';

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
      final note = decodeNote(id, await entity.readAsString());
      if (note != null) notes.add(note);
    }
    return sortByUpdated(notes);
  }

  @override
  Future<Note?> load(String id) async {
    final file = _file(id);
    if (!await file.exists()) return null;
    return decodeNote(id, await file.readAsString());
  }

  @override
  Future<void> save(Note note) async {
    await directory.create(recursive: true);
    // Write to a temporary file first so a crash never leaves half a note.
    final target = _file(note.id);
    final temp = File('${target.path}.tmp');
    await temp.writeAsString(encodeNote(note), flush: true);
    await temp.rename(target.path);
  }

  @override
  Future<void> delete(String id) async {
    final file = _file(id);
    if (await file.exists()) await file.delete();
  }
}
