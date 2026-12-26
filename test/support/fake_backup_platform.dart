// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:flutter/foundation.dart';
import 'package:kancil/backup/backup.dart';
import 'package:kancil/backup/backup_platform.dart';
import 'package:kancil/backup/zip.dart';
import 'package:kancil/backup/zip_io.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/storage/note_store.dart';

/// Saves and opens backups in memory, as if the person picked a place.
class FakeBackupPlatform implements BackupPlatform {
  /// The last backup saved, as the bytes of its file.
  Uint8List? saved;
  String? savedName;

  /// What saving answers: null as if the picker was cancelled.
  SavedBackup? saveAnswer = const SavedBackup(place: 'Drive');

  /// Thrown by save instead, to test failures.
  Object? saveError;

  /// The file the person picks when opening, or null to cancel.
  Uint8List? toOpen;
  String openName = 'kancil-backup-2026-12-22.kancil';

  int opened = 0;
  int closed = 0;

  @override
  Future<SavedBackup?> save(NoteStore store, {required String fileName}) async {
    final error = saveError;
    if (error != null) throw error;
    final sink = MemoryZipSink();
    await writeBackup(store, ZipWriter(sink));
    if (saveAnswer == null) return null;
    saved = sink.bytes;
    savedName = fileName;
    return saveAnswer;
  }

  @override
  Future<OpenedBackup?> open() async {
    opened++;
    return _read(toOpen, openName);
  }

  /// The last note shared, as the bytes of its file, and its file name.
  Uint8List? shared;
  String? sharedName;

  /// Thrown by shareNote instead, to test failures.
  Object? shareError;

  @override
  Future<void> shareNote(NoteStore store, Note note) async {
    final error = shareError;
    if (error != null) throw error;
    final sink = MemoryZipSink();
    await writeSharedNote(store, note, ZipWriter(sink));
    shared = sink.bytes;
    sharedName = sharedNoteFileName(note);
  }

  /// The file another app opened Kancil with, until it is taken.
  Uint8List? _waiting;
  String _waitingName = 'Note.kancil';

  /// Opens Kancil with [bytes], as another app would, while Kancil runs.
  void openWith(Uint8List bytes, {String name = 'Note.kancil'}) {
    _waiting = bytes;
    _waitingName = name;
    _fileOpened.notify();
  }

  /// Like [openWith], but before Kancil starts.
  void startWith(Uint8List bytes, {String name = 'Note.kancil'}) {
    _waiting = bytes;
    _waitingName = name;
  }

  @override
  Future<OpenedBackup?> takeOpenedFile() async {
    final bytes = _waiting;
    _waiting = null;
    return _read(bytes, _waitingName);
  }

  final _fileOpened = _Notifier();

  @override
  Listenable get fileOpened => _fileOpened;

  /// A save Android finished after restarting Kancil, until it is taken:
  /// a [SavedBackup], or an error to throw.
  Object? _finishedSave;

  /// Finishes a save after a restart, as Android would, while Kancil runs.
  void finishSave(Object savedOrError) {
    _finishedSave = savedOrError;
    _saveFinished.notify();
  }

  /// Like [finishSave], but before Kancil starts.
  void startWithFinishedSave(Object savedOrError) =>
      _finishedSave = savedOrError;

  @override
  Future<SavedBackup?> takeFinishedSave() async {
    final finished = _finishedSave;
    _finishedSave = null;
    if (finished == null || finished is SavedBackup) {
      return finished as SavedBackup?;
    }
    throw finished;
  }

  final _saveFinished = _Notifier();

  @override
  Listenable get saveFinished => _saveFinished;

  Future<OpenedBackup?> _read(Uint8List? bytes, String openName) async {
    if (bytes == null) return null;
    try {
      final zip = await ZipReader.open(
        MemoryZipSource(bytes),
        inflate: inflateRaw,
      );
      return OpenedBackup(
        fileName: openName,
        backup: await Backup.read(zip),
        onClose: () async => closed++,
      );
    } on ZipException {
      throw BackupException(BackupProblem.notABackup, fileName: openName);
    } on BackupException catch (e) {
      throw e.withFileName(openName);
    }
  }
}

class _Notifier extends ChangeNotifier {
  void notify() => notifyListeners();
}
