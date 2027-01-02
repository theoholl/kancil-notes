// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:material_ui/material_ui.dart'
    hide ReorderableList, SliverReorderableList;

import '../widgets/readable_width.dart';
import '../widgets/reorder/reorderable_list.dart';

import '../editing/note_editor.dart';
import '../mascot/batik_background.dart';
import '../models/block.dart';
import '../models/note.dart';
import '../storage/note_store.dart';
import '../widgets/dates.dart';
import '../widgets/blocks/block_kind.dart';
import '../widgets/blocks/block_tile.dart';
import '../widgets/blocks/formatting_bar.dart';
import '../widgets/blocks/image_picking.dart';
import '../widgets/blocks/lifted.dart';
import '../widgets/blocks/note_editing_scope.dart';
import '../widgets/blocks/styled_text_controller.dart';
import '../widgets/undo_bar.dart';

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
    this.onShare,
    this.pickImage = pickImagesWithSystem,
  });

  final NoteStore store;
  final Note note;
  final bool isNew;

  /// Called once the last save has finished after the screen closes.
  final VoidCallback? onClosed;

  /// Shares the note as a Kancil file, or null where Kancil can't share.
  final Future<void> Function(Note note)? onShare;

  /// Asks the user for pictures for an image block. Tests replace it.
  final ImagePickerCallback pickImage;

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

  /// The image block whose caption field was asked for from the title bar.
  String? _captionBlockId;

  /// The text block being edited, for the bold, italic and link buttons.
  final ValueNotifier<StyledTextController?> _formatTarget = ValueNotifier(
    null,
  );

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
    final index = _editor.removeBlock(block);
    if (index < 0) return;
    showUndoBar(
      context,
      block is ImageBlock && block.images.length == 1
          ? 'Picture deleted'
          : 'Block deleted',
      () {
        if (mounted) _editor.insertBlock(block, index);
      },
      duration: const Duration(seconds: 4),
      messenger: _messenger,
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
    if (!focused && _captionBlockId == block.id && !_keepActiveBlock) {
      setState(() => _captionBlockId = null);
    }
  }

  /// Shows the caption field of [block] and puts the cursor in it.
  void _editCaption(ImageBlock block) {
    setState(() => _captionBlockId = block.id);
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
        if (widget.onShare != null) ...[
          IconButton.filledTonal(
            tooltip: 'Share note',
            style: _roundButtonStyle(),
            icon: const Icon(Icons.share_outlined),
            onPressed: _note.isBlank ? null : _shareNote,
          ),
          const SizedBox(width: 8),
        ],
        // Deleting the whole note sits in a menu, spelled out in red, so
        // that the only bare trash can in the title bar is the one that
        // deletes a block while editing.
        PopupMenuButton<VoidCallback>(
          tooltip: 'Note options',
          style: _roundButtonStyle(),
          icon: const Icon(Icons.more_vert),
          onSelected: (action) => action(),
          itemBuilder: (context) {
            final error = Theme.of(context).colorScheme.error;
            return [
              PopupMenuItem(
                value: _deleteNote,
                child: ListTile(
                  leading: Icon(Icons.delete_outline, color: error),
                  title: Text('Delete note', style: TextStyle(color: error)),
                ),
              ),
            ];
          },
        ),
        const SizedBox(width: 8),
      ];
    }
    final index = _note.blocks.indexOf(active);
    return [
      if (active is ImageBlock)
        IconButton(
          tooltip: active.caption.trim().isEmpty
              ? 'Add caption'
              : 'Edit caption',
          icon: const Icon(Icons.subtitles_outlined),
          onPressed: () => _editCaption(active),
        ),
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

  /// Saves the latest edits, then offers the note to other apps as a
  /// Kancil file.
  Future<void> _shareNote() async {
    final share = widget.onShare;
    if (share == null) return;
    await _editor.flush();
    if (!mounted) return;
    try {
      await share(_note);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Couldn’t share the note')),
        );
      }
    }
  }

  bool _deleting = false;

  /// Closes the note and tells the list to delete it. The list removes
  /// the file only once its Undo bar has gone, so nothing is asked here.
  Future<void> _deleteNote() async {
    // A second tap while the first is still saving must not pop twice.
    if (_deleting) return;
    _deleting = true;
    // Save the latest edits first, so that Undo brings them back too.
    await _editor.flush();
    if (!mounted) return;
    _editor.markDeleted();
    Navigator.of(context).pop(true);
  }

  /// The round, tinted buttons beside the title bar while nothing is being
  /// edited, like the search button on the home screen's greeting.
  ButtonStyle _roundButtonStyle() {
    final colors = Theme.of(context).colorScheme;
    return IconButton.styleFrom(
      backgroundColor: colors.surfaceContainerHigh,
      foregroundColor: colors.onSurface,
    );
  }

  /// "Edited today, 14:05", or "Edited 3 Mar" on another day.
  String _editedLabel() {
    final updated = _note.updated;
    final now = DateTime.now();
    final today =
        updated.year == now.year &&
        updated.month == now.month &&
        updated.day == now.day;
    final date = formatShortDate(updated, now: now);
    return today ? 'Edited today, $date' : 'Edited $date';
  }

  /// A light tap of the vibration motor as a block lifts, so the pickup
  /// is felt as well as seen.
  void _dragStarted(int index) => unawaited(HapticFeedback.lightImpact());

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final blocks = _note.blocks;
    final colors = theme.colorScheme;
    final scaffold = Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        leading: _activeBlock == null
            ? Center(
                child: IconButton.filledTonal(
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  style: _roundButtonStyle(),
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              )
            : null,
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
      body: Stack(
        children: [
          const Positioned.fill(child: BatikBackground()),
          Column(
            children: [
              if (!_editor.canSave) const _NewerVersionBanner(),
              Expanded(
                // The note is one sheet of paper, like the note tiles on
                // the home screen, with the batik showing at its edges.
                // On a wide screen it keeps to a readable width in the
                // middle, and in landscape it keeps clear of a camera cutout
                // at the side.
                child: SafeArea(
                  top: false,
                  bottom: false,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final side = 8 + readableSide(constraints.maxWidth - 16);
                      return Container(
                        key: const Key('note-sheet'),
                        margin: EdgeInsets.fromLTRB(side, 4, side, 0),
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLowest,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(24),
                          ),
                        ),
                        child: _blockList(theme, blocks),
                      );
                    },
                  ),
                ),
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
        loadImage: widget.store.loadImage,
        child: scaffold,
      ),
    );
  }

  /// Lifts the block being dragged on a soft, warm glow.
  Widget _dragProxy(Widget child, int index, Animation<double> animation) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final t = Curves.easeOut.transform(animation.value);
        return Transform.scale(
          scale: 1 + 0.02 * t,
          child: DecoratedBox(
            decoration: liftedDecoration(context, t),
            child: Material(type: MaterialType.transparency, child: child),
          ),
        );
      },
      child: child,
    );
  }

  Widget _blockList(ThemeData theme, List<Block> blocks) {
    // Text starts this far in from the sheet's left edge: the handle's
    // column, then the text blocks' own padding.
    const textInset = BlockTile.handleWidth + 12;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(textInset, 20, 20, 8),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _editedLabel(),
                  key: const Key('note-edited'),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w400,
                  ),
                ),
                TextField(
                  key: const Key('note-title'),
                  controller: _title,
                  style: theme.textTheme.headlineMedium,
                  maxLines: null,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Title',
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 6),
                  ),
                  onChanged: _editor.setTitle,
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(0, 0, 8, 0),
          sliver: SliverReorderableList(
            itemCount: blocks.length,
            onReorderItem: _editor.moveBlock,
            onReorderStart: _dragStarted,
            proxyDecorator: _dragProxy,
            itemBuilder: (context, i) {
              final block = blocks[i];
              return BlockTile(
                key: ValueKey(block.id),
                block: block,
                index: i,
                autofocus: block.id == _focusBlockId,
                active: block.id == _activeBlockId,
                editCaption: block.id == _captionBlockId,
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
          padding: const EdgeInsets.fromLTRB(textInset, 0, 12, 160),
          sliver: SliverToBoxAdapter(
            child: _KeepWriting(onAdd: (kind) => _addBlock(kind)),
          ),
        ),
      ],
    );
  }
}

/// The end of a note: "Keep writing…" adds a text block, and three small
/// buttons add a checklist, pictures or a table.
class _KeepWriting extends StatelessWidget {
  const _KeepWriting({required this.onAdd});

  final ValueChanged<BlockKind> onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      children: [
        Expanded(
          child: Semantics(
            button: true,
            label: 'Keep writing',
            hint: 'Adds a text block',
            excludeSemantics: true,
            child: InkWell(
              key: Key('add-${BlockKind.text.name}-block'),
              borderRadius: BorderRadius.circular(12),
              onTap: () => onAdd(BlockKind.text),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Text(
                  'Keep writing…',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: colors.onSurfaceVariant.withValues(alpha: 0.7),
                  ),
                ),
              ),
            ),
          ),
        ),
        for (final kind in BlockKind.values)
          if (kind != BlockKind.text)
            IconButton(
              key: Key('add-${kind.name}-block'),
              tooltip: 'Add ${kind.addLabel}',
              color: colors.primary,
              icon: Icon(kind.addIcon),
              onPressed: () => onAdd(kind),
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
