// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:material_ui/material_ui.dart';

/// The notice the GPL asks an app to show: who holds the copyright, that
/// there is no warranty, that people may share Kancil under the GPL, and
/// where to read the license.
const kancilLegalNotice =
    'Copyright (C) 2026 The Kancil authors.\n\n'
    'Kancil is free software: you can share and change it under the terms '
    'of the GNU General Public License, version 3 or (at your option) any '
    'later version. It comes with ABSOLUTELY NO WARRANTY.\n\n'
    'Read the license at gnu.org/licenses/gpl-3.0.html. '
    'The source code is at github.com/theoholl/kancil-notes.';

/// Shows About Kancil. Its View licenses button lists the licenses of
/// Flutter and every package Kancil uses, which their licenses ask for.
void showKancilAbout(BuildContext context) {
  showAboutDialog(
    context: context,
    applicationName: 'Kancil',
    applicationLegalese: kancilLegalNotice,
    children: const [
      SizedBox(height: 16),
      Text(
        'A note app named after the clever mouse-deer of Indonesian '
        'folklore.',
      ),
    ],
  );
}
