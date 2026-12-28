// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:material_ui/material_ui.dart';

/// Whether an Undo bar should stay up until it is closed, rather than go
/// away by itself after a few seconds.
///
/// With TalkBack, Switch Access or another accessibility service that
/// moves focus item by item, a few seconds is often not enough to reach the
/// Undo button. Flutter used to keep such bars up by itself, but no longer
/// does once `persist` is set, so Kancil asks here.
bool keepUndoBar(BuildContext context) =>
    MediaQuery.accessibleNavigationOf(context);
