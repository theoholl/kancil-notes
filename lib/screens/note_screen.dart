// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:material_ui/material_ui.dart'
    hide ReorderableList, SliverReorderableList;

import '../widgets/reorder/reorderable_list.dart';

import '../editing/note_editor.dart';
import '../models/block.dart';
import '../models/note.dart';
import '../storage/note_store.dart';
import '../widgets/blocks/block_kind.dart';
import '../widgets/blocks/block_tile.dart';
import '../widgets/blocks/formatting_bar.dart';
import '../widgets/blocks/image_block_view.dart';
import '../widgets/blocks/note_editing_scope.dart';
import '../widgets/blocks/table_block_editor.dart';
import '../widgets/blocks/styled_text_controller.dart';

/// Shows one note as a title and a reorderable list of blocks.
///
/// Changes are saved automatically shortly after typing stops, again when
/// the app goes to the background, and again when leaving the screen. A
/// new note that is still blank when the user leaves is not kept.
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
  static const saveDelay = NoteEditor.saveDelay;

  @override
  State<NoteScreen> createState() => _NoteScreenState();
}

class _NoteScreenState extends State<NoteScreen> {
  late final NoteEditor _editor = NoteEditor(
    store: widget.store,
    note: widget.note,
    isNew: widget.isNew,
    onSaveError: _saveFailed,
  );
  late final TextEditingController _title = TextEditingController(
    text: widget.note.title,
  );

  /// Saves right away when the user switches apps, rather than waiting for
  /// the save delay, since the system may stop the app at any moment once
  /// it is in the background.
  late final AppLifecycleListener _lifecycle;

  /// Kept for messages after the screen has closed, when [context] can no
  /// longer be used.
  late ScaffoldMessengerState _messenger;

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

  /// The text block being edited, for the bold, italic and link buttons.
  final ValueNotifier<StyledTextController?> _formatTarget = ValueNotifier(
    null,
  );

  /// The table being edited, for the row and column buttons.
  final ValueNotifier<TableEditing?> _tableTarget = ValueNotifier(null);

  Note get _note => widget.note;

  @override
  void initState() {
    super.initState();
    _editor.addListener(_rebuild);
    _lifecycle = AppLifecycleListener(
      onInactive: _saveNow,
      onHide: _saveNow,
      onPause: _saveNow,
      onDetach: _saveNow,
    );
    if (widget.isNew && _note.blocks.isNotEmpty) {
      _focusNext(_note.blocks.first);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.of(context);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _title.dispose();
    _formatTarget.dispose();
    _tableTarget.dispose();
    _editor.removeListener(_rebuild);
    // The write finishes after the screen is gone; tell the caller when.
    final onClosed = widget.onClosed;
    final editor = _editor;
    unawaited(
      editor.close().whenComplete(() {
        editor.dispose();
        onClosed?.call();
      }),
    );
    super.dispose();
  }

  void _rebuild() => setState(() {});

  /// Saves pending changes now. Does nothing when there are none.
  void _saveNow() => unawaited(_editor.flush());

  void _saveFailed(Object error) {
    _messenger.showSnackBar(
      const SnackBar(content: Text('Couldn’t save the note')),
    );
  }

  /// Gives [block] focus when it is first built.
  void _focusNext(Block block) {
    _focusBlockId = block.id;
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusBlockId = null);
  }

  /// Adds a block of [kind] at [index] (the end by default). A text,
  /// checklist or table block gets the cursor; an image block asks for its
  /// pictures first.
  Future<void> _addBlock(BlockKind kind, {int? index}) async {
    final block = kind.create();
    if (block == null) return _addImage(index: index);
    _focusNext(block);
    _editor.insertBlock(block, index);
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
    _activeBlockId = null;
    _editor.insertBlock(ImageBlock(images: images), index);
  }

  /// Asks for pictures, then adds them to the end of [block].
  Future<void> _addToImageBlock(ImageBlock block) async {
    final images = await _pickImages();
    if (!mounted) return;
    _editor.addImages(block, images);
    _followFocus();
  }

  void _deleteBlock(Block block) {
    // Its editor goes away without losing focus first.
    _formatTarget.value = null;
    _tableTarget.value = null;
    final index = _editor.removeBlock(block);
    if (index < 0) return;
    _messenger.hideCurrentSnackBar();
    _messenger.showSnackBar(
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
            if (mounted) _editor.insertBlock(block, index);
          },
        ),
      ),
    );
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

  Block? get _activeBlock => _editor.blockById(_activeBlockId);

  void _moveActive(int delta) {
    final block = _activeBlock;
    if (block == null) return;
    final from = _note.blocks.indexOf(block);
    final to = from + delta;
    if (to < 0 || to >= _note.blocks.length) return;
    _editor.moveBlock(from, to);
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
      items: [
        for (final kind in BlockKind.values)
          PopupMenuItem(
            value: kind,
            child: ListTile(leading: Icon(kind.icon), title: Text(kind.label)),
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
    await _addBlock(kind, index: index < 0 ? null : index + 1);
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

  /// Closes the note and tells the list to delete it. The list removes
  /// the file only once its Undo bar has gone, so nothing is asked here.
  Future<void> _deleteNote() async {
    // Save the latest edits first, so that Undo brings them back too.
    await _editor.flush();
    if (!mounted) return;
    _editor.markDeleted();
    Navigator.of(context).pop(true);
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
    final scaffold = Scaffold(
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
          if (!_editor.canSave) const _NewerVersionBanner(),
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
    return PopScope(
      // An Undo bar left from this note would change it after it closed.
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _messenger.hideCurrentSnackBar();
      },
      child: NoteEditingScope(
        formatTarget: _formatTarget,
        tableTarget: _tableTarget,
        loadImage: widget.store.loadImage,
        child: scaffold,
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
                onChanged: _editor.setTitle,
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(4, 0, 16, 0),
          sliver: SliverReorderableList(
            itemCount: blocks.length,
            onReorderItem: _editor.moveBlock,
            proxyDecorator: _dragProxy,
            itemBuilder: (context, i) {
              final block = blocks[i];
              return BlockTile(
                key: ValueKey(block.id),
                block: block,
                index: i,
                autofocus: block.id == _focusBlockId,
                active: block.id == _activeBlockId,
                onChanged: _editor.changed,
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
                  for (final kind in BlockKind.values)
                    OutlinedButton.icon(
                      key: Key('add-${kind.name}-block'),
                      onPressed: () => _addBlock(kind),
                      icon: Icon(kind.icon),
                      label: Text(kind.label),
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

/// Says that changes to a note from a newer Kancil are not saved.
class _NewerVersionBanner extends StatelessWidget {
  const _NewerVersionBanner();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          children: [
            Icon(Icons.info_outline, color: colors.onTertiaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'This note was saved by a newer version of Kancil. '
                'Update Kancil to change it; changes made here are not saved.',
                style: TextStyle(color: colors.onTertiaryContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
