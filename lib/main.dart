// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

import 'package:material_ui/material_ui.dart';

import 'screens/notes_list_screen.dart';
import 'storage/default_store.dart';
import 'storage/note_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await openDefaultStore();
  runApp(KancilApp(store: store));
}

class KancilApp extends StatelessWidget {
  const KancilApp({super.key, required this.store});

  final NoteStore store;

  // A warm brown, after the kancil's coat.
  static const _seed = Color(0xFF8B5E3C);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kancil',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: _seed)),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: _seed,
          brightness: Brightness.dark,
        ),
      ),
      home: NotesListScreen(store: store),
    );
  }
}
