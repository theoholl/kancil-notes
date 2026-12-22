// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart'
    hide ReorderableList, ReorderableDelayedDragStartListener;

import '../../models/block.dart';
import '../reorder/reorderable_list.dart';
import 'lifted.dart';

/// Edits a checklist block: one row per item, each with a checkbox and its
/// own standard text field.
///
/// Enter adds an item below (taking any text after the cursor with it), and
/// Backspace on an empty item removes it and moves to the item above. Empty
/// items go when the cursor leaves the checklist. Press and hold an item's
/// checkbox to drag the item to a new place.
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
        if (!focused) _removeEmptyItems();
      },
      child: _list(context),
    );
  }

  Widget _list(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: ReorderableList(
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
          return _ItemRow(
            key: ValueKey(item.id),
            index: i,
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
          );
        },
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    super.key,
    required this.index,
    required this.item,
    required this.controller,
    required this.focusNode,
    required this.onChecked,
    required this.onChanged,
    required this.onSubmitted,
  });

  final int index;
  final ChecklistItem item;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<bool> onChecked;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyLarge;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Tap to tick; press and hold to drag the item.
        ReorderableDelayedDragStartListener(
          index: index,
          // Names the item it ticks, for screen readers.
          child: ValueListenableBuilder(
            valueListenable: controller,
            builder: (context, value, child) => Semantics(
              label: value.text.trim().isEmpty ? 'Empty item' : value.text,
              child: child,
            ),
            child: Checkbox(
              value: item.checked,
              onChanged: (value) => onChecked(value ?? false),
            ),
          ),
        ),
        Expanded(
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
              contentPadding: EdgeInsets.fromLTRB(0, 12, 12, 12),
            ),
            onChanged: onChanged,
            onSubmitted: (_) => onSubmitted(),
            // Keep the keyboard open; focus moves to the new item.
            onEditingComplete: () {},
          ),
        ),
      ],
    );
  }
}
