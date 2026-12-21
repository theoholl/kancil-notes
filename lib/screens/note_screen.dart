import 'dart:async';

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:material_ui/material_ui.dart'
    hide ReorderableList, SliverReorderableList;

import '../widgets/reorder/reorderable_list.dart';

import '../models/block.dart';
import '../models/note.dart';
import '../storage/note_store.dart';
import '../widgets/block_tile.dart';
import '../widgets/formatting_bar.dart';
import '../widgets/image_block_view.dart';
import '../widgets/table_block_editor.dart';
import '../widgets/styled_text_controller.dart';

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
    this.pickImage = pickImagesWithSystem,
  });

  final NoteStore store;
  final Note note;
  final bool isNew;

  /// Called once the last save has finished after the screen closes.
  final VoidCallback? onClosed;

  /// Asks the user for pictures for an image block. Tests replace it.
  final ImagePickerCallback pickImage;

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

  /// The block being edited, whose actions show in the title bar.
  String? _activeBlockId;

  /// True while the "add block" menu or the link sheet is open, which
  /// takes focus from the block for a moment; the block stays active
  /// meanwhile.
  bool _keepActiveBlock = false;

  /// The block that holds keyboard focus right now, if any.
  String? _focusedBlockId;

  /// The text block being edited, for the bold and italic buttons.
  /// The table being edited, for the row and column buttons.
  final ValueNotifier<TableEditing?> _tableTarget = ValueNotifier(null);

  final ValueNotifier<StyledTextController?> _formatTarget = ValueNotifier(
    null,
  );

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
    _formatTarget.dispose();
    _tableTarget.dispose();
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

  /// Adds a block at [index] (the end by default) and puts the cursor in it.
  void _addBlock({bool checklist = false, bool table = false, int? index}) {
    setState(() {
      final Block block = table
          ? _note.insertTableBlock(index)
          : checklist
          ? _note.insertChecklistBlock(index)
          : _note.insertTextBlock(index);
      _focusBlockId = block.id;
    });
    _changed();
  }

  /// Asks where to take pictures from, gets them and saves them. Returns
  /// the saved pictures, or an empty list if the user cancelled or nothing
  /// could be saved.
  Future<List<ImageItem>> _pickImages() async {
    void tell(String message) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }

    _keepActiveBlock = true;
    try {
      final origin = await showImageOriginSheet(context);
      if (origin == null || !mounted) return const [];
      List<PickedImage> picked;
      try {
        picked = await widget.pickImage(origin);
      } catch (_) {
        tell('Couldn’t get those pictures');
        return const [];
      }
      final saved = <ImageItem>[];
      for (final p in picked) {
        try {
          final file = await widget.store.saveImage(
            p.bytes,
            extension: p.extension,
          );
          saved.add(ImageItem(file: file, width: p.width, height: p.height));
        } catch (_) {
          tell(
            picked.length == 1
                ? 'Couldn’t save that picture'
                : 'Couldn’t save all of the pictures',
          );
          break;
        }
      }
      return saved;
    } finally {
      _keepActiveBlock = false;
    }
  }

  /// Asks for pictures, then adds them as an image block at [index] (the
  /// end by default).
  Future<void> _addImage({int? index}) async {
    final images = await _pickImages();
    if (!mounted) return;
    if (images.isEmpty) {
      _followFocus();
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _note.blocks.insert(
        (index ?? _note.blocks.length).clamp(0, _note.blocks.length),
        ImageBlock(images: images),
      );
      _activeBlockId = null;
    });
    _changed();
  }

  /// Asks for pictures, then adds them to the end of [block].
  Future<void> _addToImageBlock(ImageBlock block) async {
    final images = await _pickImages();
    if (!mounted) return;
    if (images.isNotEmpty) {
      setState(() => block.images.addAll(images));
      _changed();
    }
    _followFocus();
  }

  void _deleteBlock(Block block) {
    final index = _note.removeBlock(block.id);
    if (index < 0) return;
    // Its editor goes away without losing focus first.
    _formatTarget.value = null;
    _tableTarget.value = null;
    setState(() {});
    _changed();
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          block is ImageBlock && block.images.length == 1
              ? 'Picture deleted'
              : 'Block deleted',
        ),
        // A snack bar with an action stays until dismissed unless told
        // otherwise; this one should go away on its own.
        persist: false,
        duration: const Duration(seconds: 4),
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

  void _onBlockFocusChange(Block block, bool focused) {
    if (focused) {
      _focusedBlockId = block.id;
    } else if (_focusedBlockId == block.id) {
      _focusedBlockId = null;
    }
    if (focused) {
      if (_activeBlockId != block.id) setState(() => _activeBlockId = block.id);
    } else if (_activeBlockId == block.id && !_keepActiveBlock) {
      setState(() => _activeBlockId = null);
    }
  }

  Block? get _activeBlock {
    final id = _activeBlockId;
    if (id == null) return null;
    for (final b in _note.blocks) {
      if (b.id == id) return b;
    }
    return null;
  }

  void _moveActive(int delta) {
    final block = _activeBlock;
    if (block == null) return;
    final from = _note.blocks.indexOf(block);
    final to = from + delta;
    if (to < 0 || to >= _note.blocks.length) return;
    _moveBlock(from, to);
  }

  void _deleteActive() {
    final block = _activeBlock;
    if (block == null) return;
    FocusScope.of(context).unfocus();
    setState(() => _activeBlockId = null);
    _deleteBlock(block);
  }

  /// Makes the block that holds focus after the next frame the active one.
  void _followFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _activeBlockId = _focusedBlockId);
    });
  }

  /// Asks for a block type, then adds that block below the edited one.
  Future<void> _addBelowActive(BuildContext buttonContext) async {
    final block = _activeBlock;
    if (block == null) return;
    final button = buttonContext.findRenderObject()! as RenderBox;
    final overlay =
        Overlay.of(buttonContext).context.findRenderObject()! as RenderBox;
    final position = RelativeRect.fromRect(
      Rect.fromPoints(
        button.localToGlobal(Offset.zero, ancestor: overlay),
        button.localToGlobal(
          button.size.bottomRight(Offset.zero),
          ancestor: overlay,
        ),
      ),
      Offset.zero & overlay.size,
    );
    _keepActiveBlock = true;
    final kind = await showMenu<BlockKind>(
      context: context,
      position: position,
      items: const [
        PopupMenuItem(
          value: BlockKind.text,
          child: ListTile(leading: Icon(Icons.notes), title: Text('Text')),
        ),
        PopupMenuItem(
          value: BlockKind.checklist,
          child: ListTile(
            leading: Icon(Icons.checklist),
            title: Text('Checklist'),
          ),
        ),
        PopupMenuItem(
          value: BlockKind.image,
          child: ListTile(
            leading: Icon(Icons.image_outlined),
            title: Text('Image'),
          ),
        ),
        PopupMenuItem(
          value: BlockKind.table,
          child: ListTile(
            leading: Icon(Icons.table_chart_outlined),
            title: Text('Table'),
          ),
        ),
      ],
    );
    _keepActiveBlock = false;
    if (!mounted) return;
    if (kind == null) {
      // Cancelled: focus usually returns to the block; follow wherever it is.
      _followFocus();
      return;
    }
    final index = _note.blocks.indexOf(block);
    final below = index < 0 ? null : index + 1;
    switch (kind) {
      case BlockKind.text:
        _addBlock(index: below);
      case BlockKind.checklist:
        _addBlock(checklist: true, index: below);
      case BlockKind.table:
        _addBlock(table: true, index: below);
      case BlockKind.image:
        await _addImage(index: below);
    }
  }

  /// Asks for a link's address (and its text, when none is selected),
  /// then adds or changes the link.
  Future<void> _editLink(StyledTextController controller) async {
    final focus = FocusManager.instance.primaryFocus;
    final selection = controller.selection;
    final link = controller.link;
    _keepActiveBlock = true;
    final result = await showLinkSheet(
      context,
      url: link?.url,
      askLabel: link == null && selection.isCollapsed,
    );
    _keepActiveBlock = false;
    if (!mounted) return;
    focus?.requestFocus();
    if (result == null) return;
    controller.selection = selection;
    if (link != null) {
      controller.setLink(link.start, link.end, result.url);
    } else if (selection.isCollapsed) {
      controller.insertLink(result.label!, result.url);
    } else {
      controller.setLink(selection.start, selection.end, result.url);
    }
  }

  Future<void> _openLink(String url) async {
    var opened = false;
    try {
      opened =
          isOpenableUrl(url) &&
          await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } on PlatformException {
      opened = false;
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Couldn’t open $url')));
    }
  }

  void _doneEditing() {
    FocusScope.of(context).unfocus();
    setState(() => _activeBlockId = null);
  }

  List<Widget> _appBarActions() {
    final active = _activeBlock;
    if (active == null) {
      return [
        IconButton(
          tooltip: 'Delete note',
          icon: const Icon(Icons.delete_outline),
          onPressed: _deleteNote,
        ),
      ];
    }
    final index = _note.blocks.indexOf(active);
    return [
      if (active is ImageBlock)
        IconButton(
          tooltip: 'Add pictures',
          icon: const Icon(Icons.add_photo_alternate_outlined),
          onPressed: () => _addToImageBlock(active),
        ),
      Builder(
        builder: (buttonContext) => IconButton(
          tooltip: 'Add block below',
          icon: const Icon(Icons.add),
          onPressed: () => _addBelowActive(buttonContext),
        ),
      ),
      IconButton(
        tooltip: 'Move block up',
        icon: const Icon(Icons.arrow_upward),
        onPressed: index > 0 ? () => _moveActive(-1) : null,
      ),
      IconButton(
        tooltip: 'Move block down',
        icon: const Icon(Icons.arrow_downward),
        onPressed: index < _note.blocks.length - 1
            ? () => _moveActive(1)
            : null,
      ),
      IconButton(
        tooltip: 'Delete block',
        icon: const Icon(Icons.delete_outline),
        onPressed: _deleteActive,
      ),
      IconButton(
        tooltip: 'Done',
        icon: const Icon(Icons.check),
        onPressed: _doneEditing,
      ),
    ];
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
    // Tell the list the note is gone, so it can drop it right away.
    if (mounted) Navigator.of(context).pop(true);
  }

  /// Lifts the block being dragged with a soft shadow.
  Widget _dragProxy(Widget child, int index, Animation<double> animation) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) => Material(
        elevation: Curves.easeInOut.transform(animation.value) * 4,
        color: Colors.transparent,
        shadowColor: Theme.of(context).colorScheme.shadow,
        borderRadius: BorderRadius.circular(8),
        child: child,
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final blocks = _note.blocks;
    return Scaffold(
      appBar: AppBar(
        // Tapping these must not count as tapping outside the text field,
        // which would end editing before the button acts.
        actions: [
          TextFieldTapRegion(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: _appBarActions(),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(child: _blockList(theme, blocks)),
          // Sits right above the keyboard while a table is edited.
          ValueListenableBuilder(
            valueListenable: _tableTarget,
            builder: (context, editing, _) => editing == null
                ? const SizedBox.shrink()
                : TableBar(editing: editing),
          ),
          // Sits right above the keyboard while a text block is edited.
          ValueListenableBuilder(
            valueListenable: _formatTarget,
            builder: (context, controller, _) => controller == null
                ? const SizedBox.shrink()
                : FormattingBar(
                    controller: controller,
                    onEditLink: () => _editLink(controller),
                    onOpenLink: _openLink,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _blockList(ThemeData theme, List<Block> blocks) {
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(4, 0, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(44, 8, 0, 8),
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
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(4, 0, 16, 0),
          sliver: SliverReorderableList(
            itemCount: blocks.length,
            onReorderItem: _moveBlock,
            proxyDecorator: _dragProxy,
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
                active: block.id == _activeBlockId,
                onChanged: _changed,
                formatTarget: _formatTarget,
                tableTarget: _tableTarget,
                loadImage: widget.store.loadImage,
                onDelete: () => _deleteBlock(block),
                onAddImages: block is ImageBlock
                    ? () => _addToImageBlock(block)
                    : null,
                onFocusChange: (focused) => _onBlockFocusChange(block, focused),
              );
            },
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(4, 0, 16, 120),
          sliver: SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 0, 0, 0),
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
                  OutlinedButton.icon(
                    key: const Key('add-image-block'),
                    onPressed: _addImage,
                    icon: const Icon(Icons.image_outlined),
                    label: const Text('Image'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('add-table-block'),
                    onPressed: () => _addBlock(table: true),
                    icon: const Icon(Icons.table_chart_outlined),
                    label: const Text('Table'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The kinds of block the "add block" menu offers.
enum BlockKind { text, checklist, image, table }
