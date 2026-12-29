// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:flutter/rendering.dart' show RenderEditable;
import 'package:material_ui/material_ui.dart';

/// Holds a text field that leaves drags alone until it is tapped, so a
/// row it sits in can be swiped aside. A tap gives the field focus and puts
/// the cursor where the tap lands; once focused, the field works as usual.
class TapToEdit extends StatelessWidget {
  const TapToEdit({
    super.key,
    required this.focusNode,
    required this.controller,
    required this.child,
  });

  /// The field's focus node and controller.
  final FocusNode focusNode;
  final TextEditingController controller;

  /// The text field.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: focusNode,
      child: child,
      builder: (context, field) {
        final editing = focusNode.hasFocus;
        // The same widgets either way, so the field keeps its state.
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTapUp: editing ? null : (details) => _edit(context, details),
          child: IgnorePointer(ignoring: !editing, child: field),
        );
      },
    );
  }

  void _edit(BuildContext context, TapUpDetails details) {
    final editable = _findEditable(context.findRenderObject());
    final offset = editable == null
        ? controller.text.length
        : editable.getPositionForPoint(details.globalPosition).offset;
    controller.selection = TextSelection.collapsed(offset: offset);
    focusNode.requestFocus();
  }
}

RenderEditable? _findEditable(RenderObject? object) {
  if (object is RenderEditable) return object;
  RenderEditable? found;
  object?.visitChildren((child) => found ??= _findEditable(child));
  return found;
}

/// What shows behind a row being swiped aside to delete it.
Widget swipeToDeleteBackground(BuildContext context, Alignment alignment) {
  final colors = Theme.of(context).colorScheme;
  return Container(
    alignment: alignment,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: BoxDecoration(
      color: colors.errorContainer,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Icon(Icons.delete_outline, color: colors.onErrorContainer),
  );
}
