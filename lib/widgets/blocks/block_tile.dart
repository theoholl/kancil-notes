// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart'
    hide ReorderableDragStartListener, ReorderableDelayedDragStartListener;

import '../../models/block.dart';
import '../reorder/reorderable_list.dart';
import 'checklist_block_editor.dart';
import 'image_block_view.dart';
import 'note_editing_scope.dart';
import 'table_block_editor.dart';
import 'text_block_editor.dart';

/// One block in a note, with a drag handle on its left.
///
/// The handle shows only while the block is being edited, when the block
/// also gets a soft tint, so a note reads as plain writing otherwise. The
/// handle's place still answers a press and hold, which drags the block to
/// a new place. The block's other actions (move up, move down, delete)
/// appear in the note's title bar while the block is being edited;
/// [onFocusChange] reports that.
class BlockTile extends StatelessWidget {
  const BlockTile({
    super.key,
    required this.block,
    required this.index,
    required this.onChanged,
    required this.onFocusChange,
    this.autofocus = false,
    this.active = false,
    this.onDelete,
    this.onAddImages,
    this.editCaption = false,
  });

  final Block block;
  final int index;
  final bool autofocus;
  final VoidCallback onChanged;
  final ValueChanged<bool> onFocusChange;

  /// Whether this block is being edited; its handle is highlighted.
  final bool active;

  /// Deletes the block. Image blocks use it when their only picture is
  /// deleted in the full-screen viewer.
  final VoidCallback? onDelete;

  /// Asks for more pictures for an image block.
  final Future<void> Function()? onAddImages;

  /// For an image block: shows its caption field and puts the cursor in
  /// it, even when the caption is empty.
  final bool editCaption;

  /// Space between two blocks, the same for every kind of block.
  static const gap = 8.0;

  /// Width of the handle's column, left of every block.
  static const handleWidth = 24.0;

  /// How long the handle must be held before the block lifts. Short, so
  /// dragging feels direct, but long enough that a scroll which starts on
  /// the handle still scrolls.
  static const dragDelay = Duration(milliseconds: 150);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: gap),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          QuickDragStartListener(
            index: index,
            // Hidden from screen readers: they move blocks with the
            // block's Move up and Move down actions, or the title bar.
            // (Not a Tooltip either: its long press would block dragging.)
            child: ExcludeSemantics(
              child: MouseRegion(
                key: const Key('block-handle'),
                cursor: SystemMouseCursors.grab,
                // No taller than the smallest block, so blocks set
                // their own height and the gaps stay even.
                child: SizedBox(
                  width: handleWidth,
                  height: 48,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: AnimatedOpacity(
                        opacity: active ? 1 : 0,
                        duration: const Duration(milliseconds: 150),
                        child: Icon(
                          Icons.drag_indicator,
                          size: 20,
                          color: colors.primary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: AnimatedContainer(
              key: const Key('block-surface'),
              duration: const Duration(milliseconds: 150),
              decoration: BoxDecoration(
                color: active
                    ? colors.surfaceContainerLow
                    : colors.surfaceContainerLow.withValues(alpha: 0),
                borderRadius: BorderRadius.circular(12),
              ),
              // Pictures line up with the text of text blocks.
              padding: block is ImageBlock
                  ? const EdgeInsets.symmetric(horizontal: 12)
                  : EdgeInsets.zero,
              child: Focus(
                // Only listens: tells the note when this block is edited.
                canRequestFocus: false,
                skipTraversal: true,
                onFocusChange: onFocusChange,
                child: switch (block) {
                  final TextBlock b => TextBlockEditor(
                    key: Key('text-block-${block.id}'),
                    block: b,
                    autofocus: autofocus,
                    onChanged: onChanged,
                  ),
                  final ChecklistBlock b => ChecklistBlockEditor(
                    key: Key('checklist-block-${block.id}'),
                    block: b,
                    autofocus: autofocus,
                    onChanged: onChanged,
                  ),
                  final ImageBlock b => ImageBlockView(
                    key: Key('image-block-${block.id}'),
                    block: b,
                    loadImage:
                        NoteEditingScope.maybeOf(context)?.loadImage ??
                        (_) async => null,
                    onChanged: onChanged,
                    onDelete: onDelete,
                    onAddImages: onAddImages,
                    editCaption: editCaption,
                  ),
                  final TableBlock b => TableBlockEditor(
                    key: Key('table-block-${block.id}'),
                    block: b,
                    autofocus: autofocus,
                    onChanged: onChanged,
                  ),
                  final UnknownBlock b => _UnknownBlockView(block: b),
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Starts dragging a block after the handle is held for
/// [BlockTile.dragDelay], rather than a full long press.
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
      delay: BlockTile.dragDelay,
      debugOwner: this,
    );
  }
}

class _UnknownBlockView extends StatelessWidget {
  const _UnknownBlockView({required this.block});

  final UnknownBlock block;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        'A “${block.type}” block. This version of Kancil cannot show it yet, '
        'but it is kept when the note is saved.',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
