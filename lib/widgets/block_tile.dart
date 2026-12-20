import 'package:material_ui/material_ui.dart';

import '../models/block.dart';
import 'checklist_block_editor.dart';
import 'text_block_editor.dart';

/// One block in a note, with a slim handle on its left.
///
/// Tap the handle for the block menu (move up, move down, delete); press
/// and hold it to drag the block to a new place. A long press on the text
/// itself is left to the text field, where it selects words.
class BlockTile extends StatelessWidget {
  const BlockTile({
    super.key,
    required this.block,
    required this.index,
    required this.count,
    required this.onChanged,
    required this.onDelete,
    required this.onMove,
    this.autofocus = false,
  });

  final Block block;
  final int index;
  final int count;
  final bool autofocus;
  final VoidCallback onChanged;
  final VoidCallback onDelete;
  final ValueChanged<int> onMove;

  /// Space between two blocks, the same for every kind of block.
  static const gap = 8.0;

  Future<void> _showMenu(BuildContext context) async {
    final action = await showModalBottomSheet<_BlockAction>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.arrow_upward),
              title: const Text('Move up'),
              enabled: index > 0,
              onTap: () => Navigator.pop(context, _BlockAction.moveUp),
            ),
            ListTile(
              leading: const Icon(Icons.arrow_downward),
              title: const Text('Move down'),
              enabled: index < count - 1,
              onTap: () => Navigator.pop(context, _BlockAction.moveDown),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Delete block'),
              onTap: () => Navigator.pop(context, _BlockAction.delete),
            ),
          ],
        ),
      ),
    );
    switch (action) {
      case _BlockAction.moveUp:
        onMove(index - 1);
      case _BlockAction.moveDown:
        onMove(index + 1);
      case _BlockAction.delete:
        onDelete();
      case null:
        break;
    }
  }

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
              label: 'Block options',
              hint: 'Hold to move',
              button: true,
              child: InkWell(
                key: const Key('block-handle'),
                borderRadius: BorderRadius.circular(8),
                onTap: () => _showMenu(context),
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
                        color: theme.colorScheme.onSurfaceVariant.withValues(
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
              final UnknownBlock b => _UnknownBlockView(block: b),
            },
          ),
        ],
      ),
    );
  }
}

enum _BlockAction { moveUp, moveDown, delete }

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
