// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:material_ui/material_ui.dart';

import '../../models/block.dart';

/// The kinds of block that can be added to a note, with how each is shown
/// in the "add block" menu and at the end of a note.
enum BlockKind {
  text(Icons.notes, 'Text', Icons.notes, 'text'),
  checklist(Icons.checklist, 'Checklist', Icons.checklist, 'a checklist'),
  image(
    Icons.image_outlined,
    'Image',
    Icons.add_photo_alternate_outlined,
    'a picture',
  ),
  table(
    Icons.table_chart_outlined,
    'Table',
    Icons.table_chart_outlined,
    'a table',
  );

  const BlockKind(this.icon, this.label, this.addIcon, this.addLabel);

  final IconData icon;
  final String label;

  /// The icon of this kind's button at the end of a note.
  final IconData addIcon;

  /// What this kind's button at the end of a note adds, as in "Add
  /// a picture".
  final String addLabel;

  /// A new, empty block of this kind, or null for an image block, which
  /// needs its pictures first.
  Block? create() => switch (this) {
    text => TextBlock(),
    checklist => ChecklistBlock(),
    table => TableBlock.empty(),
    image => null,
  };
}
