// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:material_ui/material_ui.dart';

import 'image_bytes_cache.dart';
import 'styled_text_controller.dart';

/// What every block editor of a note shares: the target of the formatting bar
/// above the keyboard, and where pictures come from.
class NoteEditingScope extends InheritedWidget {
  const NoteEditingScope({
    super.key,
    required this.formatTarget,
    required this.loadImage,
    required super.child,
  });

  /// The text block being edited, for the formatting bar. A text block
  /// sets it while it has focus.
  final ValueNotifier<StyledTextController?> formatTarget;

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
      loadImage != oldWidget.loadImage;
}
