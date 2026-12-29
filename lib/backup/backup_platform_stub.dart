// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'backup_platform.dart';

/// The web build keeps notes in the browser and has no backup files yet.
BackupPlatform? backupPlatform() => null;
