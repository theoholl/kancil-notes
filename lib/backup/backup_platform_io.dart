// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../models/note.dart';
import '../storage/note_store.dart';
import 'backup.dart';
import 'backup_platform.dart';
import 'zip.dart';
import 'zip_io.dart';

BackupPlatform? backupPlatform() =>
    Platform.isAndroid ? AndroidBackupPlatform() : null;

/// Saves and opens backups with Android's own file pickers, so they can go
/// to Drive, Downloads, a USB stick or any app that offers storage.
///
/// The backup is written to a temporary file first, then MainActivity
/// copies it to the place picked. Opening works the other way round.
class AndroidBackupPlatform implements BackupPlatform {
  AndroidBackupPlatform() {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'fileOpened':
          _fileOpened.notify();
        case 'saveFinished':
          _saveFinished.notify();
      }
    });
  }

  static const _channel = MethodChannel('org.kancil/backup');

  final _fileOpened = _Notifier();

  @override
  Listenable get fileOpened => _fileOpened;

  final _saveFinished = _Notifier();

  @override
  Listenable get saveFinished => _saveFinished;

  @override
  Future<SavedBackup?> save(NoteStore store, {required String fileName}) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}${Platform.pathSeparator}$fileName');
    try {
      final out = await file.open(mode: FileMode.write);
      try {
        await writeBackup(store, ZipWriter(FileZipSink(out)));
      } finally {
        await out.close();
      }
      final reply = await _channel.invokeMapMethod<String, Object?>('save', {
        'path': file.path,
        'name': fileName,
      });
      if (reply == null) return null;
      return SavedBackup(place: reply['place'] as String?);
    } finally {
      if (await file.exists()) await file.delete();
    }
  }

  @override
  Future<OpenedBackup?> open() async =>
      _read(await _channel.invokeMapMethod<String, Object?>('open'));

  @override
  Future<OpenedBackup?> takeOpenedFile() async =>
      _read(await _channel.invokeMapMethod<String, Object?>('takeOpened'));

  @override
  Future<SavedBackup?> takeFinishedSave() async {
    final reply = await _channel.invokeMapMethod<String, Object?>(
      'takeFinishedSave',
    );
    if (reply == null) return null;
    return SavedBackup(place: reply['place'] as String?);
  }

  @override
  Future<void> shareNote(NoteStore store, Note note) async {
    // Kancil's cache, where the share sheet's apps are let in to read.
    final dir = Directory(
      '${(await getTemporaryDirectory()).path}${Platform.pathSeparator}share',
    );
    // The last shared file is no longer needed.
    if (await dir.exists()) await dir.delete(recursive: true);
    await dir.create(recursive: true);
    final name = sharedNoteFileName(note);
    final file = File('${dir.path}${Platform.pathSeparator}$name');
    final out = await file.open(mode: FileMode.write);
    try {
      await writeSharedNote(store, note, ZipWriter(FileZipSink(out)));
    } finally {
      await out.close();
    }
    await _channel.invokeMethod<void>('share', {
      'path': file.path,
      'name': name,
      'title': note.displayTitle,
    });
  }

  /// Reads the file in a reply of the "open" or "takeOpened" call.
  Future<OpenedBackup?> _read(Map<String, Object?>? reply) async {
    if (reply == null) return null;
    final file = File(reply['path']! as String);
    final name = reply['name'] as String? ?? 'The file';
    RandomAccessFile? input;
    Future<void> close() async {
      await input?.close();
      if (await file.exists()) await file.delete();
    }

    try {
      input = await file.open();
      final zip = await ZipReader.open(
        FileZipSource(input),
        inflate: inflateRaw,
      );
      return OpenedBackup(
        fileName: name,
        backup: await Backup.read(zip),
        onClose: close,
      );
    } catch (e) {
      // The copy is ours: never leave it behind.
      await close();
      if (e is ZipException) {
        throw BackupException(BackupProblem.notABackup, fileName: name);
      }
      if (e is BackupException) throw e.withFileName(name);
      rethrow;
    }
  }
}

class _Notifier extends ChangeNotifier {
  void notify() => notifyListeners();
}
