// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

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
}

/// The platform's backup support, or null where there is none (the web).
BackupPlatform? defaultBackupPlatform() => platform.backupPlatform();
