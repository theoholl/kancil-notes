// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:flutter/foundation.dart';

import '../models/note.dart';
import '../storage/note_store.dart';
import 'backup.dart';
import 'backup_platform_stub.dart'
    if (dart.library.io) 'backup_platform_io.dart'
    as platform;

/// Where a backup was saved.
class SavedBackup {
  const SavedBackup({this.place});

  /// The app or place that took the file, such as "Drive", when known.
  final String? place;
}

/// A backup file that the person picked and that Kancil could read.
class OpenedBackup {
  OpenedBackup({required this.fileName, required this.backup, this._onClose});

  final String fileName;
  final Backup backup;
  final Future<void> Function()? _onClose;
  bool _closed = false;

  /// Lets go of the file. Call it once restored or cancelled.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _onClose?.call();
  }
}

/// Saving and opening backup files with the phone's own pickers.
abstract class BackupPlatform {
  /// Writes a backup of [store] and asks the person where to save it,
  /// suggesting [fileName]. Returns null if they cancel.
  Future<SavedBackup?> save(NoteStore store, {required String fileName});

  /// Asks the person for a backup file and reads its notes. Returns null if
  /// they cancel. Throws a [BackupException] if the file can't be restored.
  Future<OpenedBackup?> open();

  /// Writes [note] to a Kancil file and offers it to other apps through
  /// the system's share sheet.
  Future<void> shareNote(NoteStore store, Note note);

  /// The Kancil file another app opened Kancil with, if one is waiting,
  /// read like [open]. Each file is handed out once. Throws a
  /// [BackupException] if it can't be read.
  Future<OpenedBackup?> takeOpenedFile();

  /// Notifies its listeners when another app opens a Kancil file while
  /// Kancil is running. Call [takeOpenedFile] then.
  Listenable get fileOpened;

  /// A backup whose save Android finished after restarting Kancil while
  /// the picker was open, if one is waiting. The [save] call that asked
  /// for it never answers then. Each is handed out once. Throws if the
  /// backup couldn't be saved.
  Future<SavedBackup?> takeFinishedSave();

  /// Notifies its listeners when such a save finishes while Kancil is
  /// running. Call [takeFinishedSave] then.
  Listenable get saveFinished;
}

/// The platform's backup support, or null where there is none (the web).
BackupPlatform? defaultBackupPlatform() => platform.backupPlatform();
