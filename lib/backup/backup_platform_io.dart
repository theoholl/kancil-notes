// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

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
  static const _channel = MethodChannel('org.kancil/backup');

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
  Future<OpenedBackup?> open() async {
    final reply = await _channel.invokeMapMethod<String, Object?>('open');
    if (reply == null) return null;
    final file = File(reply['path']! as String);
    final name = reply['name'] as String? ?? 'The file';
    final input = await file.open();
    Future<void> close() async {
      await input.close();
      if (await file.exists()) await file.delete();
    }

    try {
      final zip = await ZipReader.open(
        FileZipSource(input),
        inflate: inflateRaw,
      );
      return OpenedBackup(
        fileName: name,
        backup: await Backup.read(zip),
        onClose: close,
      );
    } on ZipException {
      await close();
      throw BackupException(BackupProblem.notABackup, fileName: name);
    } on BackupException catch (e) {
      await close();
      throw e.withFileName(name);
    } catch (_) {
      await close();
      rethrow;
    }
  }
}
