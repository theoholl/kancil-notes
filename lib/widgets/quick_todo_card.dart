// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

import 'dart:async';

import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';

import '../editing/quick_todo.dart';
import '../models/block.dart';
import 'undo_bar.dart';

/// The quick to-do list on the home screen: the tasks not ticked yet, a
/// line to add one, and a header that folds the card up.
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

  @override
  void dispose() {
    for (final t in _lingering.values) {
      t.cancel();
    }
    _add.dispose();
    _addFocus.dispose();
    super.dispose();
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
    final todo = widget.todo;
    final hasNote = todo.note != null;
    final folded = todo.folded;
    final tasks = todo.tasks;
    final open = tasks.where((i) => !i.checked).length;
    final shown = [
      for (final i in tasks)
        if (!i.checked || _lingering.containsKey(i)) i,
    ];
    final doneTasks = [
      for (final i in tasks)
        if (i.checked && !_lingering.containsKey(i)) i,
    ];
    final showDone = _showDone && doneTasks.isNotEmpty;
    // Tasks already there when the card first shows don't slide in.
    final seen = _seen ??= {...tasks};
    final animate = !MediaQuery.disableAnimationsOf(context);

    Widget taskRow(ChecklistItem item) => AnimatedOpacity(
      key: ObjectKey(item),
      opacity: _fading.contains(item) ? 0 : 1,
      duration: QuickTodoCard.fade,
      child: Dismissible(
        key: ObjectKey(item),
        onDismissed: (_) => _delete(item),
        background: _swipeBackground(colors, Alignment.centerLeft),
        secondaryBackground: _swipeBackground(colors, Alignment.centerRight),
        child: _SlideIn(
          animate: animate && seen.add(item),
          child: _TaskRow(
            item: item,
            onChanged: (checked) => _toggle(item, checked),
            onDelete: () => _delete(item),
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
      button: hasNote,
      expanded: hasNote ? !folded : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: hasNote ? () => todo.folded = !folded : null,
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
                if (hasNote) ...[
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
              ],
            ),
          ),
        ),
      ),
    );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in shown) taskRow(item),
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
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  hintText: 'Add a task',
                  border: InputBorder.none,
                  isDense: true,
                  // A one-line field 48 high, big enough to tap.
                  contentPadding: EdgeInsets.symmetric(vertical: 14),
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

Widget _swipeBackground(ColorScheme colors, Alignment alignment) => Container(
  alignment: alignment,
  padding: const EdgeInsets.symmetric(horizontal: 16),
  decoration: BoxDecoration(
    color: colors.errorContainer,
    borderRadius: BorderRadius.circular(12),
  ),
  child: Icon(Icons.delete_outline, color: colors.onErrorContainer),
);

/// One task: a checkbox and its text, struck through once ticked.
class _TaskRow extends StatelessWidget {
  const _TaskRow({
    required this.item,
    required this.onChanged,
    required this.onDelete,
  });

  final ChecklistItem item;
  final ValueChanged<bool> onChanged;

  /// Deletes the task. A swipe does it too, but screen readers and Switch
  /// Access need a named action instead.
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    // One stop for screen readers: "Buy palm sugar, checkbox, not checked".
    return MergeSemantics(
      child: Semantics(
        customSemanticsActions: {
          const CustomSemanticsAction(label: 'Delete task'): onDelete,
        },
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => onChanged(!item.checked),
          child: Row(
            children: [
              Checkbox(
                value: item.checked,
                onChanged: (v) => onChanged(v ?? false),
              ),
              Expanded(
                child: AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 150),
                  style: theme.textTheme.bodyLarge!.copyWith(
                    color: item.checked ? colors.outline : colors.onSurface,
                    decoration: item.checked
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                  child: Text(item.text),
                ),
              ),
            ],
          ),
        ),
      ),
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
