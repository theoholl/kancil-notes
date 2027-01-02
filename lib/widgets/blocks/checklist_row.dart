// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';

import '../../models/block.dart';
import '../reorder/item_grip.dart';
import 'lifted.dart';
import 'tap_to_edit.dart';

/// One item of a checklist, or one task of the home screen's to-do card:
/// a checkbox and its text, which can be edited in place and is struck
/// through once ticked. Long text wraps, with the checkbox by its first
/// line, and Enter calls [onSubmitted] instead of starting a new line.
class ChecklistRow extends StatelessWidget {
  const ChecklistRow({
    super.key,
    required this.item,
    required this.controller,
    required this.focusNode,
    required this.dragIndex,
    required this.count,
    required this.noun,
    required this.hint,
    required this.onChecked,
    required this.onChanged,
    required this.onSubmitted,
    required this.onDelete,
    required this.onMove,
    this.gripEmphasized = false,
    this.unfocusOnTapOutside = false,
  });

  final ChecklistItem item;
  final TextEditingController controller;
  final FocusNode focusNode;

  /// The row's place in its list, to move it by its grip; null if it
  /// can't be moved, like a done task.
  final int? dragIndex;

  /// How many rows it can be moved among.
  final int count;

  /// What a row is called for screen readers: "item" or "task", as in
  /// "Empty item" and "Delete task".
  final String noun;

  /// What an empty row shows.
  final String hint;

  final ValueChanged<bool> onChecked;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmitted;

  /// Deletes the row. A swipe does it too, but screen readers and Switch
  /// Access need a named action instead.
  final VoidCallback onDelete;

  /// Moves the row, for screen readers and Switch Access.
  final ValueChanged<ItemMove> onMove;

  /// Whether the grip stands out, as while a checklist is edited.
  final bool gripEmphasized;

  /// Whether a tap outside the row takes the cursor out of it.
  final bool unfocusOnTapOutside;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyLarge;
    final index = dragIndex;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The checkbox is named after its row for screen readers, and
        // carries the actions that move and delete it.
        ValueListenableBuilder(
          valueListenable: controller,
          builder: (context, value, child) => Semantics(
            label: value.text.trim().isEmpty ? 'Empty $noun' : value.text,
            customSemanticsActions: {
              if (index != null)
                ...moveActions(index: index, count: count, onMove: onMove),
              CustomSemanticsAction(label: 'Delete $noun'): onDelete,
            },
            child: child,
          ),
          child: Checkbox(
            value: item.checked,
            onChanged: (value) => onChecked(value ?? false),
          ),
        ),
        Expanded(
          child: TapToEdit(
            focusNode: focusNode,
            controller: controller,
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              maxLines: null,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.sentences,
              style: item.checked
                  ? style?.copyWith(
                      decoration: TextDecoration.lineThrough,
                      color: theme.colorScheme.onSurfaceVariant,
                    )
                  : style,
              decoration: InputDecoration(
                hintText: hint,
                border: InputBorder.none,
                isDense: true,
                // 12 above and below line the first line up with the
                // checkbox, and make a one-line row 48 high.
                contentPadding: const EdgeInsets.fromLTRB(0, 12, 4, 12),
              ),
              onChanged: onChanged,
              onSubmitted: (_) => onSubmitted(),
              // Keep the keyboard open; focus moves to the new row.
              onEditingComplete: () {},
              onTapOutside: unfocusOnTapOutside
                  ? (_) => focusNode.unfocus()
                  : null,
            ),
          ),
        ),
        if (index != null)
          ItemGrip(index: index, emphasized: gripEmphasized)
        else
          const SizedBox(width: ItemGrip.width),
      ],
    );
  }
}

/// The screen reader actions that move the row at [index] of [count]:
/// to the top and up unless it is first, down and to the bottom unless
/// it is last.
Map<CustomSemanticsAction, VoidCallback> moveActions({
  required int index,
  required int count,
  required ValueChanged<ItemMove> onMove,
}) => {
  if (index > 0) ...{
    const CustomSemanticsAction(label: 'Move to top'): () =>
        onMove(ItemMove.top),
    const CustomSemanticsAction(label: 'Move up'): () => onMove(ItemMove.up),
  },
  if (index < count - 1) ...{
    const CustomSemanticsAction(label: 'Move down'): () =>
        onMove(ItemMove.down),
    const CustomSemanticsAction(label: 'Move to bottom'): () =>
        onMove(ItemMove.bottom),
  },
};

/// A row that can be swiped aside, either way, to delete it, and that
/// stays inside its rounded list as it goes.
class SwipeToDelete extends StatelessWidget {
  const SwipeToDelete({
    super.key,
    required this.dismissKey,
    required this.onDismissed,
    required this.child,
    this.enabled = true,
  });

  final Key dismissKey;
  final VoidCallback onDismissed;
  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Dismissible(
        key: dismissKey,
        direction: enabled
            ? DismissDirection.horizontal
            : DismissDirection.none,
        onDismissed: (_) => onDismissed(),
        background: swipeToDeleteBackground(context, Alignment.centerLeft),
        secondaryBackground: swipeToDeleteBackground(
          context,
          Alignment.centerRight,
        ),
        child: child,
      ),
    );
  }
}

/// Lifts a row being dragged out of a reorderable list with
/// [liftedDecoration]'s glow.
Widget liftedProxyDecorator(
  Widget child,
  int index,
  Animation<double> animation,
) => AnimatedBuilder(
  animation: animation,
  builder: (context, child) => DecoratedBox(
    decoration: liftedDecoration(
      context,
      Curves.easeOut.transform(animation.value),
    ),
    child: child,
  ),
  child: Material(type: MaterialType.transparency, child: child),
);
