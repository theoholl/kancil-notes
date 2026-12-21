import 'package:material_ui/material_ui.dart'
    hide ReorderableDelayedDragStartListener;

import '../models/block.dart';
import 'reorder/reorderable_list.dart';
import 'checklist_block_editor.dart';
import 'image_block_view.dart';
import 'table_block_editor.dart';
import 'styled_text_controller.dart';
import 'text_block_editor.dart';

/// One block in a note, with a slim drag handle on its left.
///
/// Press and hold the handle to drag the block to a new place. The block's
/// other actions (move up, move down, delete) appear in the note's title
/// bar while the block is being edited; [onFocusChange] reports that.
class BlockTile extends StatelessWidget {
  const BlockTile({
    super.key,
    required this.block,
    required this.index,
    required this.count,
    required this.onChanged,
    required this.onFocusChange,
    this.autofocus = false,
    this.active = false,
    this.formatTarget,
    this.loadImage,
    this.onDelete,
    this.onAddImages,
    this.tableTarget,
  });

  final Block block;
  final int index;
  final int count;
  final bool autofocus;
  final VoidCallback onChanged;
  final ValueChanged<bool> onFocusChange;

  /// Whether this block is being edited; its handle is highlighted.
  final bool active;

  /// Passed to text blocks for the note's formatting bar.
  final ValueNotifier<StyledTextController?>? formatTarget;

  /// Reads pictures for image blocks.
  final ImageLoader? loadImage;

  /// Deletes the block. Image blocks use it when their only picture is
  /// deleted in the full-screen viewer.
  final VoidCallback? onDelete;

  /// Passed to tables for the note's table bar.
  final ValueNotifier<TableEditing?>? tableTarget;

  /// Asks for more pictures for an image block.
  final Future<void> Function()? onAddImages;

  /// Space between two blocks, the same for every kind of block.
  static const gap = 8.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: gap),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ReorderableDelayedDragStartListener(
            index: index,
            // Not a Tooltip: its own long press would block dragging.
            child: Semantics(
              label: 'Drag handle',
              hint: 'Hold to move the block',
              child: MouseRegion(
                key: const Key('block-handle'),
                cursor: SystemMouseCursors.grab,
                // No taller than the smallest block, so blocks set
                // their own height and the gaps stay even.
                child: SizedBox(
                  width: 24,
                  height: 48,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Icon(
                        Icons.drag_indicator,
                        size: 20,
                        color: active
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.6,
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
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
                  formatTarget: formatTarget,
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
                  loadImage: loadImage ?? (_) async => null,
                  onChanged: onChanged,
                  onDelete: onDelete,
                  onAddImages: onAddImages,
                ),
                final TableBlock b => TableBlockEditor(
                  key: Key('table-block-${block.id}'),
                  block: b,
                  autofocus: autofocus,
                  onChanged: onChanged,
                  tableTarget: tableTarget,
                ),
                final UnknownBlock b => _UnknownBlockView(block: b),
              },
            ),
          ),
        ],
      ),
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
