// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:material_ui/material_ui.dart';

/// The soft, warm glow under something lifted to be dragged, at strength
/// [t] from 0 (resting) to 1 (lifted).
BoxDecoration liftedDecoration(BuildContext context, double t) {
  final colors = Theme.of(context).colorScheme;
  final glow = colors.brightness == Brightness.dark
      ? colors.shadow
      : colors.primary;
  return BoxDecoration(
    color: colors.surfaceContainerLowest,
    borderRadius: BorderRadius.circular(14),
    boxShadow: [
      BoxShadow(
        color: glow.withValues(alpha: 0.16 * t),
        blurRadius: 28 * t,
        offset: Offset(0, 10 * t),
      ),
      BoxShadow(
        color: glow.withValues(alpha: 0.08 * t),
        blurRadius: 6 * t,
        offset: Offset(0, 2 * t),
      ),
    ],
  );
}
