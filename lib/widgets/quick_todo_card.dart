// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../editing/quick_todo.dart';
import '../models/block.dart';

/// The quick to-do list on the home screen: the tasks not ticked yet, a
/// line to add one, and a header that folds the card up.
///
/// A ticked task stays a moment, struck through, then fades away; ticking
/// it off again in that moment keeps it. Swiping a task aside deletes it.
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
    _offerUndo('Task deleted', () => todo.restore(removed));
  }

  void _clearDone() {
    final todo = widget.todo;
    final removed = todo.clearDone();
    if (removed.isEmpty) return;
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
        persist: false,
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
    final done = todo.doneCount;

    final String? count = tasks.isEmpty
        ? null
        : open == 0
        ? 'All done'
        : '$open left';

    final header = InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: hasNote ? () => todo.folded = !folded : null,
      child: SizedBox(
        height: 40,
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
                    semanticLabel: folded ? 'Unfold' : 'Fold',
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in shown)
          AnimatedOpacity(
            key: ObjectKey(item),
            opacity: _fading.contains(item) ? 0 : 1,
            duration: QuickTodoCard.fade,
            child: Dismissible(
              key: ObjectKey(item),
              onDismissed: (_) => _delete(item),
              background: _swipeBackground(colors, Alignment.centerLeft),
              secondaryBackground: _swipeBackground(
                colors,
                Alignment.centerRight,
              ),
              child: _TaskRow(
                item: item,
                onChanged: (checked) => _toggle(item, checked),
              ),
            ),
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
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  hintText: 'Add a task',
                  border: InputBorder.none,
                  isDense: true,
                ),
                onSubmitted: _submit,
                onTapOutside: (_) => _addFocus.unfocus(),
              ),
            ),
          ],
        ),
        if (done > 0 && _lingering.isEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _clearDone,
              child: Text('Clear $done done'),
            ),
          ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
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
  const _TaskRow({required this.item, required this.onChanged});

  final ChecklistItem item;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return InkWell(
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
                decoration: item.checked ? TextDecoration.lineThrough : null,
              ),
              child: Text(item.text),
            ),
          ),
        ],
      ),
    );
  }
}
