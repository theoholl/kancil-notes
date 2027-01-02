// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart'
    hide ReorderableList, ReorderableDragStartListener;

import '../../models/block.dart';
import '../reorder/item_grip.dart';
import '../reorder/reorderable_list.dart';
import '../undo_bar.dart';
import 'checklist_row.dart';

/// Edits a checklist block: one row per item, each with a checkbox and its
/// own standard text field.
///
/// Enter adds an item below (taking any text after the cursor with it), and
/// Backspace on an empty item removes it and moves to the item above. Empty
/// items go when the cursor leaves the checklist. Grab the grip at an
/// item's end to drag the item to a new place. While the checklist is being
/// edited, swipe an item aside to delete it.
///
/// While the checklist is being edited, an "Add item" line shows below the
/// items, as on the home screen's to-do card: type there and press Enter to
/// add an item at the end, and the cursor stays for the next one. It folds
/// away when the cursor leaves, so a note being read stays plain; anything
/// typed there and not yet added is added then.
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

  /// The "Add item" line's text and focus.
  final _add = TextEditingController();
  late final FocusNode _addFocus = FocusNode(debugLabel: 'checklist add item')
    ..addListener(() {
      // Keeps what was typed rather than losing it as the line folds away.
      if (!_addFocus.hasFocus) _addPending();
    });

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
    // The note is saved as its screen closes, after this.
    if (_add.text.trim().isNotEmpty) {
      _append(_add.text);
      widget.onChanged();
    }
    _add.dispose();
    _addFocus.dispose();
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

  /// Adds an item with [text] at the end of the checklist, filling a blank
  /// last item rather than leaving it. Returns whether it added one.
  bool _append(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;
    final last = _items.last;
    if (last.text.trim().isEmpty && !last.checked) {
      last.text = trimmed;
      _controllers[last.id]?.text = trimmed;
    } else {
      _items.add(ChecklistItem(text: trimmed));
    }
    return true;
  }

  /// Adds what was typed in the "Add item" line, and stays there for the
  /// next item.
  void _submitAdd(String text) {
    if (_append(text)) {
      _add.clear();
      setState(() {});
      widget.onChanged();
    }
    _addFocus.requestFocus();
  }

  /// Adds what is left in the "Add item" line, as the cursor leaves it.
  void _addPending() {
    if (!mounted || !_append(_add.text)) return;
    _add.clear();
    setState(() {});
    widget.onChanged();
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
    showUndoBar(context, 'Item deleted', () {
      if (!mounted) return;
      setState(() {
        if (_items.length == 1 && _items.first.text.trim().isEmpty) {
          _forget(_items.removeAt(0));
        }
        _items.insert(index.clamp(0, _items.length), item);
      });
      widget.onChanged();
    });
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
                ? _AddItemRow(
                    controller: _add,
                    focusNode: _addFocus,
                    onSubmitted: _submitAdd,
                  )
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
      proxyDecorator: liftedProxyDecorator,
      itemBuilder: (context, i) {
        final item = _items[i];
        return SwipeToDelete(
          key: ValueKey(item.id),
          dismissKey: ValueKey(item.id),
          // Only while the checklist is being edited, so a note being
          // read or scrolled through can't lose an item.
          enabled: _editing,
          onDismissed: () => _delete(item),
          child: ChecklistRow(
            dragIndex: i,
            count: _items.length,
            noun: 'item',
            hint: 'List item',
            gripEmphasized: _editing,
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
        );
      },
    );
  }
}

/// A line to type a new item in, added at the end of the checklist on
/// Enter. Shown while the checklist is edited. Looks like the home screen's
/// "Add a task" line.
class _AddItemRow extends StatelessWidget {
  const _AddItemRow({
    required this.controller,
    required this.focusNode,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // As wide as a checkbox, so it lines up with those above.
        ExcludeSemantics(
          child: SizedBox(
            width:
                kMinInteractiveDimension +
                theme.visualDensity.baseSizeAdjustment.dx,
            height: kMinInteractiveDimension,
            child: Icon(Icons.add, color: colors.primary),
          ),
        ),
        Expanded(
          child: TextField(
            key: const Key('checklist-add-item'),
            controller: controller,
            focusNode: focusNode,
            // Wraps long items, but Enter adds the item instead of a line.
            maxLines: null,
            keyboardType: TextInputType.text,
            textInputAction: TextInputAction.done,
            textCapitalization: TextCapitalization.sentences,
            style: theme.textTheme.bodyLarge,
            decoration: const InputDecoration(
              hintText: 'Add item',
              border: InputBorder.none,
              isDense: true,
              // Lines up with the items above, and is 48 high to tap.
              contentPadding: EdgeInsets.fromLTRB(0, 12, 4, 12),
            ),
            onSubmitted: onSubmitted,
            // Keep the keyboard open for the next item.
            onEditingComplete: () {},
          ),
        ),
      ],
    );
  }
}
