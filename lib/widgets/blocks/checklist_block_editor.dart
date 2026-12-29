// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart'
    hide ReorderableList, ReorderableDragStartListener;

import '../../models/block.dart';
import '../reorder/item_grip.dart';
import '../reorder/reorderable_list.dart';
import '../undo_bar.dart';
import 'lifted.dart';
import 'tap_to_edit.dart';

/// Edits a checklist block: one row per item, each with a checkbox and its
/// own standard text field.
///
/// Enter adds an item below (taking any text after the cursor with it), and
/// Backspace on an empty item removes it and moves to the item above. Empty
/// items go when the cursor leaves the checklist. Grab the grip at an
/// item's end to drag the item to a new place. While the checklist is being
/// edited, swipe an item aside to delete it.
///
/// While the checklist is being edited, an "Add item" row shows below the
/// items, so adding one is plain to see without knowing about Enter. It
/// folds away when the cursor leaves, so a note being read stays plain.
class ChecklistBlockEditor extends StatefulWidget {
  const ChecklistBlockEditor({
    super.key,
    required this.block,
    required this.onChanged,
    this.autofocus = false,
  });

  final ChecklistBlock block;
  final VoidCallback onChanged;
  final bool autofocus;

  @override
  State<ChecklistBlockEditor> createState() => _ChecklistBlockEditorState();
}

class _ChecklistBlockEditorState extends State<ChecklistBlockEditor> {
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, FocusNode> _focusNodes = {};

  List<ChecklistItem> get _items => widget.block.items;

  /// Whether one of the items has the cursor.
  bool _editing = false;

  TextEditingController _controller(ChecklistItem item) => _controllers
      .putIfAbsent(item.id, () => TextEditingController(text: item.text));

  FocusNode _focusNode(ChecklistItem item) => _focusNodes.putIfAbsent(
    item.id,
    () => FocusNode(
      debugLabel: 'checklist item',
      onKeyEvent: (node, event) => _onKey(item, event),
    ),
  );

  @override
  void initState() {
    super.initState();
    // See TextBlockEditor: autofocus alone does not move focus here.
    if (widget.autofocus) {
      _focus(_items.first, offset: _items.first.text.length);
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    for (final f in _focusNodes.values) {
      f.dispose();
    }
    super.dispose();
  }

  void _forget(ChecklistItem item) {
    _controllers.remove(item.id)?.dispose();
    // Dispose after the frame, since the field may still hold the node.
    final node = _focusNodes.remove(item.id);
    if (node != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => node.dispose());
    }
  }

  void _focus(ChecklistItem item, {required int offset}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final controller = _controller(item);
      controller.selection = TextSelection.collapsed(
        offset: offset.clamp(0, controller.text.length),
      );
      _focusNode(item).requestFocus();
    });
  }

  void _onSubmitted(ChecklistItem item) {
    final index = _items.indexOf(item);
    if (index < 0) return;
    final controller = _controller(item);
    final cursor = controller.selection.isValid
        ? controller.selection.baseOffset
        : controller.text.length;
    late final ChecklistItem next;
    setState(() => next = widget.block.splitItem(index, cursor));
    controller.text = item.text;
    widget.onChanged();
    _focus(next, offset: 0);
  }

  KeyEventResult _onKey(ChecklistItem item, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey != LogicalKeyboardKey.backspace) {
      return KeyEventResult.ignored;
    }
    if (_controller(item).text.isNotEmpty) return KeyEventResult.ignored;
    return _removeEmpty(item) ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  /// Removes an empty item and moves the cursor to the end of the item
  /// above (or below, for the first item). Returns whether it did.
  bool _removeEmpty(ChecklistItem item) {
    final index = _items.indexOf(item);
    if (index < 0 || !widget.block.removeItem(index)) return false;
    setState(() {});
    _forget(item);
    widget.onChanged();
    final target = _items[index > 0 ? index - 1 : 0];
    _focus(target, offset: target.text.length);
    return true;
  }

  /// Puts the cursor in a new item at the end of the checklist, or in the
  /// last item if that is still empty.
  void _addItem() {
    var last = _items.last;
    if (last.text.trim().isNotEmpty) {
      last = ChecklistItem();
      _items.add(last);
      widget.onChanged();
    }
    // Rebuilds even without a new item, so the frame that focuses comes.
    setState(() {});
    _focus(last, offset: last.text.length);
  }

  /// Deletes [item], offering to undo it.
  void _delete(ChecklistItem item) {
    final index = _items.indexOf(item);
    if (index < 0) return;
    setState(() {
      _items.removeAt(index);
      // A checklist always has an item.
      if (_items.isEmpty) _items.add(ChecklistItem());
    });
    _forget(item);
    widget.onChanged();
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Item deleted'),
        persist: keepUndoBar(context),
        showCloseIcon: keepUndoBar(context),
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            if (!mounted) return;
            setState(() {
              if (_items.length == 1 && _items.first.text.trim().isEmpty) {
                _forget(_items.removeAt(0));
              }
              _items.insert(index.clamp(0, _items.length), item);
            });
            widget.onChanged();
          },
        ),
      ),
    );
  }

  /// Moves [item] as [move] says, for a screen reader's action.
  void _move(ChecklistItem item, ItemMove move) {
    final from = _items.indexOf(item);
    if (from < 0) return;
    final to = movedIndex(move, from, _items.length);
    if (to == from) return;
    setState(() => widget.block.moveItem(from, to));
    widget.onChanged();
  }

  /// Removes the empty items, keeping one if all are empty, since a
  /// checklist always has an item.
  void _removeEmptyItems() {
    if (!mounted) return;
    final empty = [
      for (final i in _items)
        if (i.text.trim().isEmpty) i,
    ];
    if (empty.length == _items.length) empty.removeAt(0);
    if (empty.isEmpty) return;
    setState(() => _items.removeWhere(empty.contains));
    empty.forEach(_forget);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      // Only listens: tidies up when the cursor leaves the checklist.
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) {
        if (mounted) setState(() => _editing = focused);
        if (!focused) _removeEmptyItems();
      },
      child: _list(context),
    );
  }

  Widget _list(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _itemList(context),
          // Folds away when the cursor leaves the checklist.
          AnimatedSize(
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: _editing
                ? _AddItemRow(onTap: _addItem)
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  Widget _itemList(BuildContext context) {
    return ReorderableList(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _items.length,
      onReorderItem: (from, to) {
        setState(() => widget.block.moveItem(from, to));
        widget.onChanged();
      },
      proxyDecorator: (child, index, animation) => AnimatedBuilder(
        animation: animation,
        builder: (context, child) => DecoratedBox(
          decoration: liftedDecoration(
            context,
            Curves.easeOut.transform(animation.value),
          ),
          child: child,
        ),
        child: Material(type: MaterialType.transparency, child: child),
      ),
      itemBuilder: (context, i) {
        final item = _items[i];
        return ClipRRect(
          key: ValueKey(item.id),
          // A swiped item stays inside the block.
          borderRadius: BorderRadius.circular(12),
          child: Dismissible(
            key: ValueKey(item.id),
            // Only while the checklist is being edited, so a note being
            // read or scrolled through can't lose an item.
            direction: _editing
                ? DismissDirection.horizontal
                : DismissDirection.none,
            onDismissed: (_) => _delete(item),
            background: swipeToDeleteBackground(context, Alignment.centerLeft),
            secondaryBackground: swipeToDeleteBackground(
              context,
              Alignment.centerRight,
            ),
            child: _ItemRow(
              index: i,
              count: _items.length,
              editing: _editing,
              item: item,
              controller: _controller(item),
              focusNode: _focusNode(item),
              onChecked: (value) {
                setState(() => item.checked = value);
                widget.onChanged();
              },
              onChanged: (value) {
                item.text = value;
                widget.onChanged();
              },
              onSubmitted: () => _onSubmitted(item),
              onDelete: () => _delete(item),
              onMove: (move) => _move(item, move),
            ),
          ),
        );
      },
    );
  }
}

/// Adds an item at the end of the checklist. Shown while it is edited.
class _AddItemRow extends StatelessWidget {
  const _AddItemRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    // Tapping it must not count as tapping outside the item being edited,
    // or the cursor would leave the checklist and the row fold away.
    return TextFieldTapRegion(
      child: Semantics(
        button: true,
        label: 'Add item',
        excludeSemantics: true,
        child: InkWell(
          key: const Key('checklist-add-item'),
          // Leaves the cursor where it is until the new item takes it.
          canRequestFocus: false,
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Row(
            children: [
              // As wide as a checkbox, so it lines up with those above.
              SizedBox(
                width:
                    kMinInteractiveDimension +
                    theme.visualDensity.baseSizeAdjustment.dx,
                height: kMinInteractiveDimension,
                child: Icon(Icons.add, color: colors.primary),
              ),
              Expanded(
                child: Text(
                  'Add item',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.index,
    required this.count,
    required this.editing,
    required this.item,
    required this.controller,
    required this.focusNode,
    required this.onChecked,
    required this.onChanged,
    required this.onSubmitted,
    required this.onDelete,
    required this.onMove,
  });

  final int index;

  /// How many items the checklist has.
  final int count;

  /// Whether the checklist is being edited; its grips stand out.
  final bool editing;
  final ChecklistItem item;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<bool> onChecked;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmitted;

  /// Deletes the item. A swipe does it too, but screen readers and Switch
  /// Access need a named action instead.
  final VoidCallback onDelete;

  /// Moves the item, for screen readers and Switch Access.
  final ValueChanged<ItemMove> onMove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyLarge;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Names the item it ticks, for screen readers.
        ValueListenableBuilder(
          valueListenable: controller,
          builder: (context, value, child) => Semantics(
            label: value.text.trim().isEmpty ? 'Empty item' : value.text,
            customSemanticsActions: {
              if (index > 0) ...{
                const CustomSemanticsAction(label: 'Move to top'): () =>
                    onMove(ItemMove.top),
                const CustomSemanticsAction(label: 'Move up'): () =>
                    onMove(ItemMove.up),
              },
              if (index < count - 1) ...{
                const CustomSemanticsAction(label: 'Move down'): () =>
                    onMove(ItemMove.down),
                const CustomSemanticsAction(label: 'Move to bottom'): () =>
                    onMove(ItemMove.bottom),
              },
              const CustomSemanticsAction(label: 'Delete item'): onDelete,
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
              // Wraps long items, but Enter adds a new item instead of a line.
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
              decoration: const InputDecoration(
                hintText: 'List item',
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.fromLTRB(0, 12, 4, 12),
              ),
              onChanged: onChanged,
              onSubmitted: (_) => onSubmitted(),
              // Keep the keyboard open; focus moves to the new item.
              onEditingComplete: () {},
            ),
          ),
        ),
        ItemGrip(index: index, emphasized: editing),
      ],
    );
  }
}
