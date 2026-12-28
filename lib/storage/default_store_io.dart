// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'file_note_store.dart';
import 'note_store.dart';

Future<NoteStore> openStore() => FileNoteStore.inAppDocuments();
