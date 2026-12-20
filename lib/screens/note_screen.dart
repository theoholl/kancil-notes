import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/block.dart';
import '../models/note.dart';
import '../storage/note_store.dart';
import '../widgets/block_tile.dart';

/// Shows one note as a title and a reorderable list of blocks.
///
/// Changes are saved automatically shortly after typing stops, and again
/// when leaving the screen. A new note that is still blank when the user
/// leaves is not kept.
class NoteScreen extends StatefulWidget {
  const NoteScreen({
    super.key,
    required this.store,
    required this.note,
    this.isNew = false,
    this.onClosed,
  });

  final NoteStore store;
  final Note note;
  final bool isNew;

  /// Called once the last save has finished after the screen closes.
  final VoidCallback? onClosed;

  /// How long to wait after the last change before saving.
  static const saveDelay = Duration(milliseconds: 600);

  @override
  State<NoteScreen> createState() => _NoteScreenState();
}

class _NoteScreenState extends State<NoteScreen> {
  late final TextEditingController _title = TextEditingController(
    text: widget.note.title,
  );
  Timer? _saveTimer;
  bool _dirty = false;
  bool _deleted = false;
  bool _everSaved = false;

  /// The block that should take focus when it is first built.
  String? _focusBlockId;

  Note get _note => widget.note;

  @override
  void initState() {
    super.initState();
    _everSaved = !widget.isNew;
    if (widget.isNew && _note.blocks.isNotEmpty) {
      _focusBlockId = _note.blocks.first.id;
    }
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _title.dispose();
    // The write finishes after the screen is gone; tell the caller when.
    final onClosed = widget.onClosed;
    _flush().whenComplete(() => onClosed?.call());
    super.dispose();
  }

  void _changed() {
    _dirty = true;
    _saveTimer?.cancel();
    _saveTimer = Timer(NoteScreen.saveDelay, _flush);
  }

  Future<void> _flush() async {
    _saveTimer?.cancel();
    if (_deleted) return;
    if (widget.isNew && _note.isBlank) {
      // Don't keep a new note that is still empty; remove it if it was
      // saved while the user was typing.
      if (_everSaved) {
        _everSaved = false;
        await widget.store.delete(_note.id);
      }
      return;
    }
    if (!_dirty) return;
    _dirty = false;
    _note.updated = DateTime.now();
    _everSaved = true;
    await widget.store.save(_note);
  }

  void _addBlock({bool checklist = false}) {
    setState(() {
      final block = checklist
          ? _note.insertChecklistBlock()
          : _note.insertTextBlock();
      _focusBlockId = block.id;
    });
    _changed();
  }

  void _deleteBlock(Block block) {
    final index = _note.removeBlock(block.id);
    if (index < 0) return;
    setState(() {});
    _changed();
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Block deleted'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            if (!mounted) return;
            setState(
              () => _note.blocks.insert(
                index.clamp(0, _note.blocks.length),
                block,
              ),
            );
            _changed();
          },
        ),
      ),
    );
  }

  void _moveBlock(int from, int to) {
    setState(() => _note.moveBlock(from, to));
    _changed();
  }

  Future<void> _deleteNote() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this note?'),
        content: const Text('The note file is removed from this device.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    _deleted = true;
    _saveTimer?.cancel();
    await widget.store.delete(_note.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final blocks = _note.blocks;
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: 'Delete note',
            icon: const Icon(Icons.delete_outline),
            onPressed: _deleteNote,
          ),
        ],
      ),
      body: ReorderableListView.builder(
        buildDefaultDragHandles: false,
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 120),
        header: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            key: const Key('note-title'),
            controller: _title,
            style: theme.textTheme.headlineSmall,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'Title',
              border: InputBorder.none,
            ),
            onChanged: (value) {
              _note.title = value;
              _changed();
            },
          ),
        ),
        itemCount: blocks.length,
        onReorderItem: _moveBlock,
        itemBuilder: (context, i) {
          final block = blocks[i];
          final autofocus = block.id == _focusBlockId;
          if (autofocus) _focusBlockId = null;
          return BlockTile(
            key: ValueKey(block.id),
            block: block,
            index: i,
            count: blocks.length,
            autofocus: autofocus,
            onChanged: _changed,
            onDelete: () => _deleteBlock(block),
            onMove: (to) => _moveBlock(i, to),
          );
        },
        footer: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const Key('add-text-block'),
                onPressed: _addBlock,
                icon: const Icon(Icons.notes),
                label: const Text('Text'),
              ),
              OutlinedButton.icon(
                key: const Key('add-checklist-block'),
                onPressed: () => _addBlock(checklist: true),
                icon: const Icon(Icons.checklist),
                label: const Text('Checklist'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
