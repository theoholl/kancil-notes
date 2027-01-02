// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

/// Kancil's backup file: every note, picture and the To do list in one
/// `.kancil` file, to move to a new phone or keep somewhere safe.
///
/// The file is a plain zip that holds the notes folder just as Kancil keeps
/// it on the phone, plus a small file that says what it is:
///
/// ```text
/// kancil-backup.json                  what this is, when it was made
/// notes/20261221-183005-mf2k3a.json   one readable JSON file per note
/// notes/images/20261221-183112-q7x2pd.jpg
/// ```
///
/// So a backup stays readable without Kancil: unzip it and open the files.
///
/// A note shared with someone else is the same kind of file holding just
/// that note and its pictures, with `kancil-note` as its format. Opening it
/// always adds a new note, so it never replaces one already on the phone.
library;

import 'dart:convert';
import 'dart:typed_data';

import '../models/block.dart';
import '../models/note.dart';
import '../storage/note_store.dart';
import 'zip.dart';

/// The extension of backup files, without the dot.
const backupExtension = 'kancil';

/// The file inside a backup that says what it is.
const manifestName = 'kancil-backup.json';

/// The `format` field of [manifestName].
const backupFormat = 'kancil-backup';

/// The `format` field of [manifestName] in a file that shares one note.
const sharedNoteFormat = 'kancil-note';

/// The version of the backup layout. Raise it when a change would make
/// older versions of Kancil restore a backup wrongly.
const backupVersion = 1;

/// The name a new backup file gets, such as `kancil-backup-2026-12-22.kancil`.
String backupFileName(DateTime now) {
  String two(int n) => n.toString().padLeft(2, '0');
  return 'kancil-backup-${now.year}-${two(now.month)}-${two(now.day)}'
      '.$backupExtension';
}

/// The name a shared note's file gets: its title, such as
/// `Trip to Yogyakarta.kancil`, without characters that some apps or file
/// systems refuse.
String sharedNoteFileName(Note note) {
  var name = note.displayTitle
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f\x7f]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  // Hidden files start with a dot.
  name = name.replaceFirst(RegExp(r'^\.+'), '').trim();
  if (name.runes.length > 60) {
    name = String.fromCharCodes(name.runes.take(60)).trim();
  }
  if (name.isEmpty) name = 'Note';
  return '$name.$backupExtension';
}

/// Why a file can't be restored.
enum BackupProblem {
  /// Not a Kancil backup, or too damaged to read.
  notABackup,

  /// Made by a newer Kancil, which this version may misread.
  newerVersion,
}

class BackupException implements Exception {
  const BackupException(this.problem, {this.fileName});

  final BackupProblem problem;

  /// The name of the file that was picked, when known.
  final String? fileName;

  BackupException withFileName(String? name) =>
      BackupException(problem, fileName: name);

  @override
  String toString() => 'BackupException: ${problem.name} ($fileName)';
}

/// How many of each thing a backup holds, or would hold.
class BackupContents {
  const BackupContents({
    required this.notes,
    required this.pictures,
    this.todoTasks,
    this.bytes,
  });

  /// Notes, not counting the To do list.
  final int notes;
  final int pictures;

  /// Tasks on the To do list, or null if there is no list.
  final int? todoTasks;

  /// About how big the file is, when known.
  final int? bytes;
}

/// The most note text a backup may hold, all notes together. Notes are
/// read into memory before restoring, unlike pictures. A lifetime of notes
/// is a few megabytes.
const maxBackupNotesSize = 256 << 20;

/// Whether [id] can be a note's file name. Anything else in a backup (for
/// example a name that climbs out of the notes folder) is ignored.
bool isNoteId(String id) => RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(id);

/// The tasks of a To do list note: its first checklist, without blanks.
List<ChecklistItem> _tasksOf(Note todo) {
  for (final b in todo.blocks) {
    if (b is ChecklistBlock) {
      return [
        for (final i in b.items)
          if (i.text.trim().isNotEmpty) i,
      ];
    }
  }
  return const [];
}

/// The To do list among [notes]: the latest, should there be several, as
/// on the home screen.
Note? _todoOf(Iterable<Note> notes) {
  Note? todo;
  for (final n in notes) {
    if (n.isQuickTodo && (todo == null || n.updated.isAfter(todo.updated))) {
      todo = n;
    }
  }
  return todo;
}

/// A note's file, as written into a backup. Like [encodeNote], but a note
/// from a newer Kancil keeps its version number, so it isn't passed off
/// as one this version wrote.
String _noteFile(Note note) => note.isFromNewerVersion
    ? '${noteJsonEncoder.convert({...note.toJson(), 'version': note.fileVersion})}\n'
    : encodeNote(note);

/// What a backup of [store] would hold right now, for the Back up screen.
Future<BackupContents> describeStore(NoteStore store) async {
  final notes = await store.listNotes();
  final pictures = <String>{for (final n in notes) ...n.imageFiles};
  var bytes = 0;
  for (final n in notes) {
    bytes += utf8.encode(_noteFile(n)).length;
  }
  var found = 0;
  for (final file in pictures) {
    final size = await store.imageSize(file);
    if (size == null) continue;
    found++;
    bytes += size;
  }
  return _contentsOf(notes, _todoOf(notes), pictures: found, bytes: bytes);
}

/// The counts of [notes], with [todo] as their To do list.
BackupContents _contentsOf(
  Iterable<Note> notes,
  Note? todo, {
  required int pictures,
  int? bytes,
}) => BackupContents(
  notes: notes.where((n) => !n.isQuickTodo).length,
  pictures: pictures,
  todoTasks: todo == null ? null : _tasksOf(todo).length,
  bytes: bytes,
);

/// Writes every note of [store], and every picture they show, into [zip],
/// then finishes it.
///
/// Pictures are read one at a time, so a large backup never has to fit in
/// memory. A picture that is gone from the phone is left out.
Future<BackupContents> writeBackup(
  NoteStore store,
  ZipWriter zip, {
  DateTime? now,
}) async {
  final notes = await store.listNotes();
  final noteCount = notes.where((n) => !n.isQuickTodo).length;
  final pictures = await _writeZip(
    store,
    zip,
    notes,
    now: now ?? DateTime.now(),
    format: backupFormat,
    noteCount: noteCount,
    about:
        'A backup of Kancil, a free and open source note app. Each note '
        'is a JSON file in the notes folder, with its pictures in '
        'notes/images. To restore it, open Kancil, tap ⋮ and then '
        '"Back up and restore".',
  );
  return _contentsOf(notes, _todoOf(notes), pictures: pictures);
}

/// Writes [note] and the pictures it shows into [zip], as a file to share
/// with someone else, then finishes it. A picture that is gone from the
/// phone is left out.
Future<void> writeSharedNote(
  NoteStore store,
  Note note,
  ZipWriter zip, {
  DateTime? now,
}) async {
  await _writeZip(
    store,
    zip,
    [note],
    now: now ?? DateTime.now(),
    format: sharedNoteFormat,
    noteCount: 1,
    about:
        'A note shared from Kancil, a free and open source note app. The '
        'note is a JSON file in the notes folder, with its pictures in '
        'notes/images. Open this file with Kancil to add the note.',
  );
}

/// Writes [notes] and the pictures they show into [zip], then a
/// [manifestName] with [format], [noteCount] and [about], then finishes
/// it. Returns how many pictures it wrote.
///
/// Pictures are read one at a time, so a large backup never has to fit in
/// memory. A picture that is gone from the phone is left out.
Future<int> _writeZip(
  NoteStore store,
  ZipWriter zip,
  List<Note> notes, {
  required DateTime now,
  required String format,
  required int noteCount,
  required String about,
}) async {
  for (final note in notes) {
    await zip.addFile(
      'notes/${note.id}.json',
      utf8.encode(_noteFile(note)),
      modified: note.updated,
    );
  }
  final files = <String>{for (final n in notes) ...n.imageFiles}.toList()
    ..sort();
  var pictures = 0;
  for (final file in files) {
    if (!isImageFile(file)) continue;
    final bytes = await store.loadImage(file);
    if (bytes == null) continue;
    await zip.addFile('notes/$file', bytes, modified: now);
    pictures++;
  }
  final manifest = {
    'format': format,
    'version': backupVersion,
    'created': now.toUtc().toIso8601String(),
    'notes': noteCount,
    'pictures': pictures,
    'about': about,
  };
  await zip.addFile(
    manifestName,
    utf8.encode('${noteJsonEncoder.convert(manifest)}\n'),
    modified: now,
  );
  await zip.finish();
  return pictures;
}

/// A backup file that has been opened: its notes, read and checked, and
/// its pictures, read when restored.
class Backup {
  Backup._({
    required this._zip,
    required this.created,
    required this.notes,
    required this._images,
    required this.unreadableNotes,
    this.isSharedNote = false,
  });

  final ZipReader _zip;

  /// Whether the file shares one note, rather than backing up all of them.
  /// Its notes are added as new notes.
  final bool isSharedNote;

  /// When the backup was made, if it says.
  final DateTime? created;

  /// Every note in the backup that could be read, the To do list too.
  final List<Note> notes;

  /// Pictures by their name in the notes folder, such as `images/x.jpg`.
  final Map<String, ZipEntry> _images;

  /// How many note files in the backup couldn't be read and are skipped.
  final int unreadableNotes;

  /// The To do list in the backup, if any. A shared note is never one.
  Note? get todo => isSharedNote ? null : _todoOf(notes);

  /// The note a shared note file adds, or null if it holds none or this
  /// is a backup. Should a hand-made file hold more than one, the one
  /// changed last.
  Note? get sharedNote =>
      isSharedNote ? notes.where((n) => !n.isQuickTodo).firstOrNull : null;

  BackupContents get contents {
    final todo = this.todo;
    final shown = <String>{
      for (final n in notes)
        if (!n.isQuickTodo || identical(n, todo)) ...n.imageFiles,
    };
    return _contentsOf(
      notes,
      todo,
      pictures: shown.where(_images.containsKey).length,
    );
  }

  /// The bytes of picture [file], or null if it isn't in the backup or is
  /// damaged.
  Future<Uint8List?> image(String file) async {
    final entry = _images[file];
    if (entry == null) return null;
    try {
      return await _zip.read(entry);
    } on ZipException {
      return null;
    }
  }

  /// Reads the notes of the backup in [zip].
  ///
  /// Throws a [BackupException] if it isn't a Kancil backup, or if it was
  /// made by a newer Kancil.
  static Future<Backup> read(ZipReader zip) async {
    // Usually at the top, but a backup that was unzipped and zipped again
    // may have everything inside a folder.
    String? manifestPath;
    for (final name in zip.entries.keys) {
      if (name != manifestName && !name.endsWith('/$manifestName')) continue;
      if (manifestPath == null || name.length < manifestPath.length) {
        manifestPath = name;
      }
    }
    if (manifestPath == null) {
      throw const BackupException(BackupProblem.notABackup);
    }
    final prefix = manifestPath.substring(
      0,
      manifestPath.length - manifestName.length,
    );

    Object? manifest;
    try {
      manifest = jsonDecode(
        utf8.decode(await zip.read(zip.entries[manifestPath]!)),
      );
    } on FormatException {
      manifest = null;
    } on ZipException {
      manifest = null;
    }
    final format = manifest is Map ? manifest['format'] : null;
    if (manifest is! Map ||
        (format != backupFormat && format != sharedNoteFormat)) {
      throw const BackupException(BackupProblem.notABackup);
    }
    final version = manifest['version'];
    if (version is! int) throw const BackupException(BackupProblem.notABackup);
    if (version > backupVersion) {
      throw const BackupException(BackupProblem.newerVersion);
    }
    final created = manifest['created'];

    final notesFolder = '${prefix}notes/';
    final notes = <Note>[];
    final images = <String, ZipEntry>{};
    var unreadable = 0;
    var notesSize = 0;
    for (final MapEntry(key: name, value: entry) in zip.entries.entries) {
      if (!name.startsWith(notesFolder)) continue;
      final path = name.substring(notesFolder.length);
      if (isImageFile(path)) {
        images[path] = entry;
        continue;
      }
      if (path.contains('/') || !path.endsWith('.json')) continue;
      final id = path.substring(0, path.length - '.json'.length);
      if (!isNoteId(id)) continue;
      notesSize += entry.size;
      if (notesSize > maxBackupNotesSize) {
        throw const BackupException(BackupProblem.notABackup);
      }
      Note? note;
      try {
        note = decodeNote(id, utf8.decode(await zip.read(entry)));
      } on ZipException {
        note = null;
      } on FormatException {
        note = null;
      }
      if (note == null) {
        unreadable++;
        continue;
      }
      // Restoring would save it in this version's format and lose what
      // the newer one added. Same as opening such a note: update first.
      if (note.isFromNewerVersion) {
        throw const BackupException(BackupProblem.newerVersion);
      }
      notes.add(note);
    }
    return Backup._(
      zip: zip,
      created: created is String ? DateTime.tryParse(created)?.toLocal() : null,
      notes: sortByUpdated(notes),
      images: images,
      unreadableNotes: unreadable,
      isSharedNote: format == sharedNoteFormat,
    );
  }
}

/// What restoring a backup did.
class RestoreResult {
  const RestoreResult({
    this.added = 0,
    this.updated = 0,
    this.alreadyHere = 0,
    this.tasksAdded = 0,
    this.todoRestored = false,
    this.missingPictures = 0,
    this.unreadableNotes = 0,
    this.sharedNote,
  });

  /// The note added from a shared note file, to open it.
  final Note? sharedNote;

  /// Notes that weren't on the phone. The To do list isn't counted.
  final int added;

  /// Notes on the phone that the backup had a newer copy of.
  final int updated;

  /// Notes whose copy on the phone is as new as the backup's, or newer.
  final int alreadyHere;

  /// Tasks from the backup's To do list added to the phone's.
  final int tasksAdded;

  /// Whether the backup's To do list was saved whole, because the phone
  /// had none.
  final bool todoRestored;

  /// Pictures that restored notes show but that the backup lacks, or that
  /// are damaged in it.
  final int missingPictures;

  /// Note files in the backup that couldn't be read.
  final int unreadableNotes;

  /// Notes that changed on the phone.
  int get restored => added + updated;
}

/// Adds the notes of [backup] to [store]. Nothing on the phone is deleted.
///
/// A shared note file ([Backup.isSharedNote]) adds its note as a new note,
/// with a new file name, even if the phone has a copy of it: it may well
/// be the person's own note, sent back after a friend changed it.
///
/// - A note that isn't on the phone is added.
/// - A note that is on the phone too (the same file name) keeps whichever
///   copy was changed last.
/// - The To do list: if the phone has none, the backup's is restored
///   whole. Otherwise the backup's tasks that aren't on the phone's list
///   are added to the end of it, so there is still one list. That holds
///   for the same list too: tasks cleared or deleted since the backup come
///   back, as deleted notes do, while the phone's own tasks stay as they
///   are.
///
/// Each note's pictures are saved before the note, so that a note never
/// points to a picture that isn't there yet.
Future<RestoreResult> restoreBackup(
  NoteStore store,
  Backup backup, {
  DateTime? now,
}) async {
  if (backup.isSharedNote) return _addSharedNote(store, backup, now: now);
  final onPhone = {for (final n in await store.listNotes()) n.id: n};
  final phoneTodo = _todoOf(onPhone.values);
  final backupTodo = backup.todo;
  // The phone's list is never replaced, even by a newer copy, and never
  // wins over the backup either: tasks are only ever added to it.
  final mergeTodo = backupTodo != null && phoneTodo != null;

  var added = 0, updated = 0, alreadyHere = 0, missing = 0;
  var todoRestored = false;
  for (final note in backup.notes) {
    // Only one To do list, the latest, as on the home screen.
    if (note.isQuickTodo && (!identical(note, backupTodo) || mergeTodo)) {
      continue;
    }
    final mine = onPhone[note.id];
    // The To do list isn't counted as a note, as on the home screen.
    final counted = !note.isQuickTodo;
    if (mine != null && !note.updated.isAfter(mine.updated)) {
      if (counted) alreadyHere++;
      continue;
    }
    missing += await _restorePictures(store, backup, note);
    await store.save(note);
    if (!counted) {
      todoRestored = true;
      continue;
    }
    if (mine == null) {
      added++;
    } else {
      updated++;
    }
  }

  var tasksAdded = 0;
  if (mergeTodo) {
    final have = {for (final t in _tasksOf(phoneTodo)) t.text.trim()};
    final newTasks = [
      for (final t in _tasksOf(backupTodo))
        if (have.add(t.text.trim()))
          ChecklistItem(text: t.text, checked: t.checked, extra: {...t.extra}),
    ];
    if (newTasks.isNotEmpty) {
      var list = phoneTodo.blocks.whereType<ChecklistBlock>().firstOrNull;
      if (list == null) {
        list = ChecklistBlock(items: []);
        phoneTodo.insertBlock(list);
      }
      // A checklist always has an item; a blank one at the end goes, so
      // the new tasks follow the last real one.
      while (list.items.length > 1 &&
          list.items.last.text.trim().isEmpty &&
          !list.items.last.checked) {
        list.items.removeLast();
      }
      if (list.items.length == 1 && list.items.single.text.trim().isEmpty) {
        list.items.clear();
      }
      list.items.addAll(newTasks);
      phoneTodo.updated = now ?? DateTime.now();
      await store.save(phoneTodo);
      tasksAdded = newTasks.length;
    }
  }

  return RestoreResult(
    added: added,
    updated: updated,
    alreadyHere: alreadyHere,
    tasksAdded: tasksAdded,
    todoRestored: todoRestored,
    missingPictures: missing,
    unreadableNotes: backup.unreadableNotes,
  );
}

/// Adds the note of a shared note file as a new note. See [restoreBackup].
Future<RestoreResult> _addSharedNote(
  NoteStore store,
  Backup backup, {
  DateTime? now,
}) async {
  final shared = backup.sharedNote;
  if (shared == null) {
    return RestoreResult(unreadableNotes: backup.unreadableNotes);
  }
  final missing = await _restorePictures(store, backup, shared);
  final note = Note(
    id: newNoteId(),
    title: shared.title,
    blocks: shared.blocks,
    created: shared.created,
    // New on this phone, so it comes first in the list.
    updated: now ?? DateTime.now(),
    extra: {...shared.extra},
  );
  await store.save(note);
  return RestoreResult(
    added: 1,
    missingPictures: missing,
    unreadableNotes: backup.unreadableNotes,
    sharedNote: note,
  );
}

/// Saves the pictures [note] shows from [backup] into [store], and
/// returns how many the backup lacks or has damaged.
///
/// Picture names are made unique when a picture is added, so one that is
/// already on the phone is the same picture and is kept as it is.
Future<int> _restorePictures(NoteStore store, Backup backup, Note note) async {
  var missing = 0;
  for (final file in note.imageFiles.toSet()) {
    if (!isImageFile(file)) continue;
    if (await store.imageSize(file) != null) continue;
    final bytes = await backup.image(file);
    if (bytes == null) {
      missing++;
      continue;
    }
    await store.restoreImage(file, bytes);
  }
  return missing;
}
