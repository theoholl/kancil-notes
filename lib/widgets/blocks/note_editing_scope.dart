// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

import 'package:material_ui/material_ui.dart';

import 'image_block_view.dart';
import 'styled_text_controller.dart';
import 'table_block_editor.dart';

/// What every block editor of a note shares: the targets of the bars above
/// the keyboard, and where pictures come from.
class NoteEditingScope extends InheritedWidget {
  const NoteEditingScope({
    super.key,
    required this.formatTarget,
    required this.tableTarget,
    required this.loadImage,
    required super.child,
  });

  /// The text block being edited, for the formatting bar. A text block
  /// sets it while it has focus.
  final ValueNotifier<StyledTextController?> formatTarget;

  /// The table being edited, for the table bar. A table sets it while one
  /// of its cells has focus.
  final ValueNotifier<TableEditing?> tableTarget;

  /// Reads pictures for image blocks.
  final ImageLoader loadImage;

  /// The nearest scope, or null outside a note. Doesn't make [context]
  /// rebuild when the scope changes; the scope's values never change while
  /// a note is open.
  static NoteEditingScope? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<NoteEditingScope>();

  @override
  bool updateShouldNotify(NoteEditingScope oldWidget) =>
      formatTarget != oldWidget.formatTarget ||
      tableTarget != oldWidget.tableTarget ||
      loadImage != oldWidget.loadImage;
}
