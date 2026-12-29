// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

// Runs Kancil in the browser with sample notes, for the README's
// screenshots. See tool/screenshots/take.js.

import 'package:kancil/backup/backup_history.dart';
import 'package:kancil/backup/backup_platform.dart';
import 'package:kancil/main.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/storage/default_store.dart';
import 'package:kancil/storage/note_store.dart';
import 'package:material_ui/material_ui.dart';

import 'sample_notes.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await openDefaultStore();
  if ((await store.listNotes()).isEmpty) {
    for (final entry in sampleNotes.entries) {
      await store.save(decodeNote(entry.key, entry.value)!);
    }
    await LastBackup(at: DateTime(2026, 12, 26, 21, 4), place: 'Drive').write();
  }
  runApp(KancilApp(store: store, backup: _ScreenshotBackup()));
}

/// Shows the back up screen in the browser, where there are no file
/// pickers. Saving and opening do nothing.
class _ScreenshotBackup implements BackupPlatform {
  final _never = ChangeNotifier();

  @override
  Future<SavedBackup?> save(
    NoteStore store, {
    required String fileName,
  }) async => null;

  @override
  Future<OpenedBackup?> open() async => null;

  @override
  Future<void> shareNote(NoteStore store, Note note) async {}

  @override
  Future<OpenedBackup?> takeOpenedFile() async => null;

  @override
  Listenable get fileOpened => _never;

  @override
  Future<SavedBackup?> takeFinishedSave() async => null;

  @override
  Listenable get saveFinished => _never;
}
