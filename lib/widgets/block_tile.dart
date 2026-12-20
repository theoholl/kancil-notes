import 'package:material_ui/material_ui.dart';

import '../models/block.dart';
import 'checklist_block_editor.dart';
import 'text_block_editor.dart';

enum _BlockAction { moveUp, moveDown, delete }

/// One block in a note, with a drag handle and a menu.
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ReorderableDragStartListener(
            index: index,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 14, 4, 14),
              child: Icon(
                Icons.drag_indicator,
                semanticLabel: 'Drag to reorder',
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.6,
                ),
              ),
            ),
          ),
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
          PopupMenuButton<_BlockAction>(
            tooltip: 'Block options',
            icon: Icon(
              Icons.more_vert,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            onSelected: (action) => switch (action) {
              _BlockAction.moveUp => onMove(index - 1),
              _BlockAction.moveDown => onMove(index + 1),
              _BlockAction.delete => onDelete(),
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: _BlockAction.moveUp,
                enabled: index > 0,
                child: const ListTile(
                  leading: Icon(Icons.arrow_upward),
                  title: Text('Move up'),
                ),
              ),
              PopupMenuItem(
                value: _BlockAction.moveDown,
                enabled: index < count - 1,
                child: const ListTile(
                  leading: Icon(Icons.arrow_downward),
                  title: Text('Move down'),
                ),
              ),
              const PopupMenuItem(
                value: _BlockAction.delete,
                child: ListTile(
                  leading: Icon(Icons.delete_outline),
                  title: Text('Delete block'),
                ),
              ),
            ],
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
      margin: const EdgeInsets.symmetric(vertical: 6),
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
