import 'dart:typed_data';

import 'package:kancil/backup/backup.dart';
import 'package:kancil/backup/backup_platform.dart';
import 'package:kancil/backup/zip.dart';
import 'package:kancil/backup/zip_io.dart';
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
    final bytes = toOpen;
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
