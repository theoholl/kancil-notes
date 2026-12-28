// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:async';

import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart'
    hide ReorderableList, ReorderableDragStartListener;

import '../editing/quick_todo.dart';
import '../models/block.dart';
import 'blocks/lifted.dart';
import 'blocks/tap_to_edit.dart';
import 'reorder/item_grip.dart';
import 'reorder/reorderable_list.dart';
import 'undo_bar.dart';

/// The quick to-do list on the home screen: the tasks not ticked yet, a
/// line to add one, and a header that folds the card up.
///
/// Tasks are edited in place, as in a checklist in a note: Enter adds a
/// task below (taking any text after the cursor with it), and Backspace on
/// an empty task removes it. A task left blank goes when the cursor leaves
/// it.
///
/// Grab the grip at a task's end to drag it to a new place, or tap the
/// grip to move it to the top, up, down or to the bottom.
///
/// A ticked task stays a moment, struck through, then fades away; ticking
/// it off again in that moment keeps it. Swiping a task aside deletes it.
/// "Show done" lists the ticked tasks under the others, to untick or clear.
class QuickTodoCard extends StatefulWidget {
  const QuickTodoCard({super.key, required this.todo});

  final QuickTodo todo;

  /// How long a ticked task stays before it goes.
  static const linger = Duration(milliseconds: 1200);

  /// How long a ticked task takes to fade away.
  static const fade = Duration(milliseconds: 200);

  @override
  State<QuickTodoCard> createState() => _QuickTodoCardState();
}

class _QuickTodoCardState extends State<QuickTodoCard> {
  final _add = TextEditingController();
  final _addFocus = FocusNode();

  /// Ticked tasks still shown, struck through, until their time is up.
  final _lingering = <ChecklistItem, Timer>{};

  /// Ticked tasks fading away, after their time is up.
  final _fading = <ChecklistItem>{};

  /// Whether the ticked tasks show, under the others.
  bool _showDone = false;

  /// The tasks shown so far. One that isn't, such as one just added, slides
  /// in.
  Set<ChecklistItem>? _seen;

  /// The task being typed in, shown even while blank.
  ChecklistItem? _editing;

  final _controllers = <ChecklistItem, TextEditingController>{};
  final _focusNodes = <ChecklistItem, FocusNode>{};

  @override
  void dispose() {
    for (final t in _lingering.values) {
      t.cancel();
    }
    for (final c in _controllers.values) {
      c.dispose();
    }
    for (final f in _focusNodes.values) {
      f.dispose();
    }
    _add.dispose();
    _addFocus.dispose();
    super.dispose();
  }

  TextEditingController _controller(ChecklistItem item) {
    final controller = _controllers.putIfAbsent(
      item,
      () => TextEditingController(text: item.text),
    );
    // The text can change elsewhere, such as an undo.
    if (controller.text != item.text && !_focusNode(item).hasFocus) {
      controller.text = item.text;
    }
    return controller;
  }

  FocusNode _focusNode(ChecklistItem item) => _focusNodes.putIfAbsent(item, () {
    final node = FocusNode(
      debugLabel: 'quick to-do task',
      onKeyEvent: (node, event) => _onKey(item, event),
    );
    node.addListener(() => _onFocusChange(item, node.hasFocus));
    return node;
  });

  void _onFocusChange(ChecklistItem item, bool focused) {
    if (!mounted) return;
    if (focused) {
      if (!identical(_editing, item)) setState(() => _editing = item);
      return;
    }
    if (identical(_editing, item)) setState(() => _editing = null);
    // A task left blank goes, as there is nothing to undo.
    if (widget.todo.removeBlank(item)) _forget(item);
  }

  void _forget(ChecklistItem item) {
    _controllers.remove(item)?.dispose();
    // After the frame, since the field may still hold the node.
    final node = _focusNodes.remove(item);
    if (node != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => node.dispose());
    }
  }

  /// Whether [item] is listed with the open tasks: it isn't ticked, or was
  /// ticked a moment ago, and has text or is being typed in.
  bool _isShown(ChecklistItem item) {
    if (item.checked && !_lingering.containsKey(item)) return false;
    return item.text.trim().isNotEmpty ||
        (identical(item, _editing) && !item.checked);
  }

  /// Lets go of the fields of tasks that are no longer on the list, such
  /// as after a restore loaded a new one. A deleted task that comes back
  /// with Undo simply gets new ones.
  void _forgetGone() {
    final items = widget.todo.items.toSet();
    for (final item in {..._controllers.keys, ..._focusNodes.keys}) {
      if (!items.contains(item)) _forget(item);
    }
  }

  void _focus(FocusNode node, TextEditingController controller, int offset) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      controller.selection = TextSelection.collapsed(
        offset: offset.clamp(0, controller.text.length),
      );
      node.requestFocus();
    });
  }

  /// Enter in a task: the text after the cursor moves to a new task below.
  void _split(ChecklistItem item) {
    final controller = _controller(item);
    final cursor = controller.selection.isValid
        ? controller.selection.baseOffset
        : controller.text.length;
    final next = widget.todo.split(item, cursor);
    if (next == null) return;
    controller.text = item.text;
    setState(() => _editing = next);
    _focus(_focusNode(next), _controller(next), 0);
  }

  KeyEventResult _onKey(ChecklistItem item, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey != LogicalKeyboardKey.backspace ||
        _controller(item).text.isNotEmpty) {
      return KeyEventResult.ignored;
    }
    // Backspace on an empty task: on to the end of the task above, or to
    // the line that adds one. Leaving the task removes it.
    final items = widget.todo.items;
    final index = items.indexOf(item);
    ChecklistItem? above;
    for (var i = index - 1; i >= 0; i--) {
      final candidate = items[i];
      if (!identical(candidate, item) && _isShown(candidate)) {
        above = candidate;
        break;
      }
    }
    if (above == null) {
      _addFocus.requestFocus();
    } else {
      _focus(_focusNode(above), _controller(above), above.text.length);
    }
    return KeyEventResult.handled;
  }

  void _submit(String text) {
    if (widget.todo.add(text) != null) _add.clear();
    // Stay in the field for the next task.
    _addFocus.requestFocus();
  }

  void _toggle(ChecklistItem item, bool checked) {
    if (_fading.contains(item)) return;
    widget.todo.setChecked(item, checked);
    _lingering.remove(item)?.cancel();
    // With nothing done left, the done list starts hidden next time.
    if (widget.todo.doneCount == 0) _showDone = false;
    if (checked) {
      _lingering[item] = Timer(QuickTodoCard.linger, () {
        if (!mounted) return;
        final fade = MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : QuickTodoCard.fade;
        setState(() => _fading.add(item));
        _lingering[item] = Timer(fade, () {
          if (!mounted) return;
          setState(() {
            _fading.remove(item);
            _lingering.remove(item);
          });
        });
      });
    }
    setState(() {});
  }

  /// Moves the task at [from] among the [shown] ones so that it ends up
  /// at [to].
  void _move(List<ChecklistItem> shown, int from, int to) {
    if (from == to) return;
    final order = [...shown];
    final item = order.removeAt(from);
    order.insert(to, item);
    final at = order.indexOf(item);
    final next = at + 1 < order.length ? order[at + 1] : null;
    widget.todo.move(item, before: next, after: at > 0 ? order[at - 1] : null);
  }

  /// Moves [item], one of the [shown] tasks, as [move] says.
  void _moveBy(List<ChecklistItem> shown, ChecklistItem item, ItemMove move) {
    final from = shown.indexOf(item);
    if (from < 0) return;
    _move(shown, from, movedIndex(move, from, shown.length));
  }

  Future<void> _askMove(List<ChecklistItem> shown, ChecklistItem item) async {
    final index = shown.indexOf(item);
    if (index < 0) return;
    final move = await showMoveItemSheet(
      context,
      text: item.text,
      index: index,
      count: shown.length,
    );
    if (move != null && mounted) _moveBy(shown, item, move);
  }

  void _delete(ChecklistItem item) {
    _lingering.remove(item)?.cancel();
    _fading.remove(item);
    final todo = widget.todo;
    final removed = todo.remove(item);
    if (removed.isEmpty) return;
    if (todo.doneCount == 0) setState(() => _showDone = false);
    _offerUndo('Task deleted', () => todo.restore(removed));
  }

  void _clearDone() {
    final todo = widget.todo;
    final removed = todo.clearDone();
    if (removed.isEmpty) return;
    setState(() => _showDone = false);
    _offerUndo(
      removed.length == 1
          ? '1 task cleared'
          : '${removed.length} tasks cleared',
      () => todo.restore(removed),
    );
  }

  void _offerUndo(String message, VoidCallback undo) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        persist: keepUndoBar(context),
        showCloseIcon: keepUndoBar(context),
        duration: const Duration(seconds: 5),
        action: SnackBarAction(label: 'Undo', onPressed: undo),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.todo,
      builder: (context, _) => _card(context),
    );
  }

  Widget _card(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    _forgetGone();
    final todo = widget.todo;
    final folded = todo.folded;
    final tasks = todo.tasks;
    final open = tasks.where((i) => !i.checked).length;
    final shown = todo.items.where(_isShown).toList();
    final doneTasks = [
      for (final i in tasks)
        if (i.checked && !_lingering.containsKey(i)) i,
    ];
    final showDone = _showDone && doneTasks.isNotEmpty;
    // Tasks already there when the card first shows don't slide in.
    final seen = _seen ??= {...tasks};
    final animate = !MediaQuery.disableAnimationsOf(context);

    Widget taskRow(ChecklistItem item, {int? dragIndex}) => AnimatedOpacity(
      key: ObjectKey(item),
      opacity: _fading.contains(item) ? 0 : 1,
      duration: QuickTodoCard.fade,
      // A swiped task stays inside the card.
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Dismissible(
          key: ObjectKey(item),
          onDismissed: (_) => _delete(item),
          background: swipeToDeleteBackground(context, Alignment.centerLeft),
          secondaryBackground: swipeToDeleteBackground(
            context,
            Alignment.centerRight,
          ),
          child: _SlideIn(
            animate: animate && seen.add(item),
            child: _TaskRow(
              item: item,
              dragIndex: dragIndex,
              count: shown.length,
              onMove: (move) => _moveBy(shown, item, move),
              onAskMove: () => _askMove(shown, item),
              controller: _controller(item),
              focusNode: _focusNode(item),
              onChecked: (checked) => _toggle(item, checked),
              onTextChanged: (text) => todo.setText(item, text),
              onSubmitted: () => _split(item),
              onDelete: () => _delete(item),
            ),
          ),
        ),
      ),
    );

    final String? count = tasks.isEmpty
        ? null
        : open == 0
        ? 'All done'
        : '$open left';

    final header = Semantics(
      container: true,
      button: true,
      expanded: !folded,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => todo.folded = !folded,
        child: SizedBox(
          height: 48,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'To do',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
                if (count != null)
                  Text(
                    count,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                const SizedBox(width: 8),
                AnimatedRotation(
                  turns: folded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Icon(
                    Icons.expand_less,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReorderableList(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: shown.length,
          onReorderItem: (from, to) => _move(shown, from, to),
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
          itemBuilder: (context, i) => taskRow(shown[i], dragIndex: i),
        ),
        Row(
          children: [
            const SizedBox(width: 12),
            Icon(Icons.add, color: colors.primary),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                key: const Key('quick-todo-add'),
                controller: _add,
                focusNode: _addFocus,
                // Wraps long tasks, but Enter adds the task instead of a
                // line.
                maxLines: null,
                keyboardType: TextInputType.text,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  hintText: 'Add a task',
                  border: InputBorder.none,
                  isDense: true,
                  // A one-line field 48 high, big enough to tap.
                  contentPadding: EdgeInsets.fromLTRB(0, 12, 12, 12),
                ),
                onSubmitted: _submit,
                onTapOutside: (_) => _addFocus.unfocus(),
              ),
            ),
          ],
        ),
        if (doneTasks.isNotEmpty)
          Row(
            children: [
              TextButton.icon(
                onPressed: () => setState(() => _showDone = !_showDone),
                icon: AnimatedRotation(
                  turns: showDone ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: const Icon(Icons.expand_more, size: 18),
                ),
                label: Text(
                  showDone ? 'Hide done' : 'Show ${doneTasks.length} done',
                ),
              ),
              const Spacer(),
              if (showDone)
                TextButton(onPressed: _clearDone, child: const Text('Clear')),
            ],
          ),
        if (showDone)
          for (final item in doneTasks) taskRow(item),
      ],
    );

    // A light panel, meant to sit inside the greeting.
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 2, 6, 2),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [header, if (!folded) body],
          ),
        ),
      ),
    );
  }
}

/// One task: a checkbox and its text, which can be edited, struck
/// through once ticked. Long text wraps, with the checkbox by its first
/// line.
class _TaskRow extends StatelessWidget {
  const _TaskRow({
    required this.item,
    this.dragIndex,
    required this.count,
    required this.onMove,
    required this.onAskMove,
    required this.controller,
    required this.focusNode,
    required this.onChecked,
    required this.onTextChanged,
    required this.onSubmitted,
    required this.onDelete,
  });

  final ChecklistItem item;

  /// The task's place in its list, to move it by its grip; null if it
  /// can't be moved, like a done task.
  final int? dragIndex;

  /// How many tasks can be moved among.
  final int count;

  /// Moves the task, for screen readers and Switch Access.
  final ValueChanged<ItemMove> onMove;

  /// Opens the sheet of moves.
  final VoidCallback onAskMove;

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<bool> onChecked;
  final ValueChanged<String> onTextChanged;
  final VoidCallback onSubmitted;

  /// Deletes the task. A swipe does it too, but screen readers and Switch
  /// Access need a named action instead.
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final style = theme.textTheme.bodyLarge!.copyWith(
      color: item.checked ? colors.outline : colors.onSurface,
      decoration: item.checked ? TextDecoration.lineThrough : null,
    );
    final index = dragIndex;
    // The checkbox is named after its task for screen readers, and carries
    // the actions that move and delete it.
    final checkbox = ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, child) => Semantics(
        label: value.text.trim().isEmpty ? 'Empty task' : value.text,
        customSemanticsActions: {
          if (index != null && index > 0) ...{
            const CustomSemanticsAction(label: 'Move to top'): () =>
                onMove(ItemMove.top),
            const CustomSemanticsAction(label: 'Move up'): () =>
                onMove(ItemMove.up),
          },
          if (index != null && index < count - 1) ...{
            const CustomSemanticsAction(label: 'Move down'): () =>
                onMove(ItemMove.down),
            const CustomSemanticsAction(label: 'Move to bottom'): () =>
                onMove(ItemMove.bottom),
          },
          const CustomSemanticsAction(label: 'Delete task'): onDelete,
        },
        child: child,
      ),
      child: Checkbox(
        value: item.checked,
        onChanged: (v) => onChecked(v ?? false),
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        checkbox,
        Expanded(
          child: TapToEdit(
            focusNode: focusNode,
            controller: controller,
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              // Wraps long tasks, but Enter adds a task instead of a line.
              maxLines: null,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.sentences,
              style: style,
              decoration: const InputDecoration(
                hintText: 'Task',
                border: InputBorder.none,
                isDense: true,
                // 12 above and below line the first line up with the
                // checkbox, and make a one-line task 48 high.
                contentPadding: EdgeInsets.fromLTRB(0, 12, 4, 12),
              ),
              onChanged: onTextChanged,
              onSubmitted: (_) => onSubmitted(),
              // Keep the keyboard open; focus moves to the new task.
              onEditingComplete: () {},
              onTapOutside: (_) => focusNode.unfocus(),
            ),
          ),
        ),
        if (index != null)
          ItemGrip(index: index, onTap: onAskMove)
        else
          const SizedBox(width: ItemGrip.width),
      ],
    );
  }
}

/// Opens up and fades in when first built, if [animate].
class _SlideIn extends StatefulWidget {
  const _SlideIn({required this.animate, required this.child});

  final bool animate;
  final Widget child;

  @override
  State<_SlideIn> createState() => _SlideInState();
}

class _SlideInState extends State<_SlideIn>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: widget.animate ? 0 : 1,
  );
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOut,
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) unawaited(_controller.forward());
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizeTransition(
      sizeFactor: _curve,
      alignment: Alignment.topCenter,
      child: FadeTransition(opacity: _curve, child: widget.child),
    );
  }
}
