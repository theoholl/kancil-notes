// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'note_store.dart';
import 'default_store_web.dart'
    if (dart.library.io) 'default_store_io.dart'
    as platform;

/// Opens the store that fits the platform: files on Android, browser
/// storage on the web.
Future<NoteStore> openDefaultStore() => platform.openStore();
