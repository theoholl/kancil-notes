// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:material_ui/material_ui.dart';

import 'backup/backup_platform.dart';
import 'screens/notes_list_screen.dart';
import 'storage/default_store.dart';
import 'storage/note_store.dart';
import 'widgets/system_bars.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await openDefaultStore();
  runApp(KancilApp(store: store, backup: defaultBackupPlatform()));
}

class KancilApp extends StatelessWidget {
  const KancilApp({super.key, required this.store, this.backup});

  final NoteStore store;

  /// Saves and opens backup files; null where there are none (the web).
  final BackupPlatform? backup;

  // A warm brown, after the kancil's coat.
  static const _seed = Color(0xFF8B5E3C);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kancil',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      home: NotesListScreen(store: store, backup: backup),
    );
  }

  static ThemeData _theme(Brightness brightness) => ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: _seed, brightness: brightness),
    // The title bars are see-through, so the status bar's icons can't
    // follow their colour: they follow the paper's instead.
    appBarTheme: AppBarTheme(systemOverlayStyle: systemBarsStyle(brightness)),
  );
}
