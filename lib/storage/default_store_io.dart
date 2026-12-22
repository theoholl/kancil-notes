// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

import 'file_note_store.dart';
import 'note_store.dart';

Future<NoteStore> openStore() => FileNoteStore.inAppDocuments();
