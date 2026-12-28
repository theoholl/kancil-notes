// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart'
    hide
        ReorderableList,
        ReorderableDragStartListener,
        ReorderableDelayedDragStartListener;

import 'reorderable_list.dart';

/// How long a handle must be held before what it moves lifts. Short, so
/// dragging feels direct, but long enough that a scroll which starts on
/// the handle still scrolls, and a tap stays a tap.
const quickDragDelay = Duration(milliseconds: 150);

/// Starts dragging after the handle is held for [quickDragDelay], rather
/// than a full long press.
class QuickDragStartListener extends ReorderableDragStartListener {
  const QuickDragStartListener({
    super.key,
    required super.child,
    required super.index,
    super.enabled,
  });

  @override
  MultiDragGestureRecognizer createRecognizer() {
    return DelayedMultiDragGestureRecognizer(
      delay: quickDragDelay,
      debugOwner: this,
    );
  }
}

/// The grip at the trailing edge of a checklist item: grab it to drag the
/// item to a new place, or tap it for a sheet of moves.
///
/// It sits at the other end of the row from the checkbox, so ticking and
/// moving never get mixed up.
class ItemGrip extends StatelessWidget {
  const ItemGrip({
    super.key,
    required this.index,
    required this.onTap,
    this.emphasized = false,
  });

  /// The item's place in its [ReorderableList].
  final int index;

  /// Opens the sheet of moves.
  final VoidCallback onTap;

  /// Whether the grip stands out, as it does while its list is edited.
  final bool emphasized;

  /// Width of the grip, at the end of every item row.
  static const width = 40.0;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return QuickDragStartListener(
      index: index,
      // Hidden from screen readers: they move items with the item's Move
      // actions instead. (Not a Tooltip either: its long press would block
      // dragging.)
      child: ExcludeSemantics(
        child: MouseRegion(
          cursor: SystemMouseCursors.grab,
          child: GestureDetector(
            key: const Key('item-grip'),
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: SizedBox(
              width: width,
              height: 48,
              child: Icon(
                Icons.drag_handle,
                size: 20,
                color: emphasized
                    ? colors.onSurfaceVariant
                    : colors.outlineVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Where to move an item, from the sheet [showMoveItemSheet] opens.
enum ItemMove { top, up, down, bottom }

/// The place item [from] goes to after [move], in a list of [count].
int movedIndex(ItemMove move, int from, int count) => switch (move) {
  ItemMove.top => 0,
  ItemMove.up => (from - 1).clamp(0, count - 1),
  ItemMove.down => (from + 1).clamp(0, count - 1),
  ItemMove.bottom => count - 1,
};

/// Asks where to move item [index] of [count], titled with the item's
/// [text]. Moves that would leave it where it is are left out.
Future<ItemMove?> showMoveItemSheet(
  BuildContext context, {
  required String text,
  required int index,
  required int count,
}) {
  final first = index == 0;
  final last = index == count - 1;
  return showModalBottomSheet<ItemMove>(
    context: context,
    showDragHandle: true,
    builder: (context) {
      final theme = Theme.of(context);
      Widget button(ItemMove move, IconData icon, String label, bool can) =>
          Expanded(
            child: FilledButton.tonalIcon(
              key: Key('move-${move.name}'),
              onPressed: can ? () => Navigator.pop(context, move) : null,
              icon: Icon(icon, size: 18),
              label: Text(label, maxLines: 1, softWrap: false),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 48),
              ),
            ),
          );
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                child: Text(
                  text.trim().isEmpty ? 'Empty item' : text.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              Row(
                spacing: 8,
                children: [
                  button(ItemMove.top, Icons.vertical_align_top, 'Top', !first),
                  button(ItemMove.up, Icons.arrow_upward, 'Up', !first),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                spacing: 8,
                children: [
                  button(ItemMove.down, Icons.arrow_downward, 'Down', !last),
                  button(
                    ItemMove.bottom,
                    Icons.vertical_align_bottom,
                    'Bottom',
                    !last,
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}
