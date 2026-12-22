// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

import 'package:material_ui/material_ui.dart';

import '../../models/block.dart';

/// The kinds of block that can be added to a note, with how each is shown
/// in the "add block" buttons and menu.
enum BlockKind {
  text(Icons.notes, 'Text'),
  checklist(Icons.checklist, 'Checklist'),
  image(Icons.image_outlined, 'Image'),
  table(Icons.table_chart_outlined, 'Table');

  const BlockKind(this.icon, this.label);

  final IconData icon;
  final String label;

  /// A new, empty block of this kind, or null for an image block, which
  /// needs its pictures first.
  Block? create() => switch (this) {
    text => TextBlock(),
    checklist => ChecklistBlock(),
    table => TableBlock.empty(),
    image => null,
  };
}
