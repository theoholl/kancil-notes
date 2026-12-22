// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../editing/quick_todo.dart';
import '../mascot/leaping_kancil.dart';
import '../models/block.dart';

/// The quick to-do list on the home screen: the tasks not ticked yet, a
/// line to add one, and a header that folds the card up.
///
/// A ticked task stays a moment, struck through, then goes. When the last
/// one is ticked, Kancil leaps for joy.
class QuickTodoCard extends StatefulWidget {
  const QuickTodoCard({
    super.key,
    required this.todo,
    required this.onOpen,
    this.onCelebrating,
  });

  final QuickTodo todo;

  /// Opens the list as a whole note.
  final VoidCallback onOpen;

  /// Called with true when Kancil comes to the card to leap, and with false
  /// when it has gone back.
  final ValueChanged<bool>? onCelebrating;

  /// How long a ticked task stays before it goes.
  static const linger = Duration(milliseconds: 1200);

  /// How long Kancil stays after its leap.
  static const afterLeap = Duration(milliseconds: 1200);

  @override
  State<QuickTodoCard> createState() => _QuickTodoCardState();
}

class _QuickTodoCardState extends State<QuickTodoCard> {
  final _add = TextEditingController();
  final _addFocus = FocusNode();

  /// Ticked tasks still shown, struck through, until their time is up.
  final _lingering = <ChecklistItem, Timer>{};

  bool _celebrating = false;
  Timer? _celebrationEnd;

  @override
  void dispose() {
    for (final t in _lingering.values) {
      t.cancel();
    }
    _celebrationEnd?.cancel();
    if (_celebrating) widget.onCelebrating?.call(false);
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
    final todo = widget.todo;
    final wasOpen = todo.open.isNotEmpty;
    todo.setChecked(item, checked);
    _lingering.remove(item)?.cancel();
    if (checked) {
      _lingering[item] = Timer(QuickTodoCard.linger, () {
        if (mounted) setState(() => _lingering.remove(item));
      });
      if (wasOpen && todo.open.isEmpty) _celebrate();
    }
    setState(() {});
  }

  void _celebrate() {
    if (MediaQuery.disableAnimationsOf(context)) return;
    _celebrationEnd?.cancel();
    setState(() => _celebrating = true);
    widget.onCelebrating?.call(true);
  }

  void _leapDone() {
    _celebrationEnd = Timer(QuickTodoCard.afterLeap, () {
      if (!mounted) return;
      setState(() => _celebrating = false);
      widget.onCelebrating?.call(false);
    });
  }

  void _clearDone() {
    final todo = widget.todo;
    final removed = todo.clearDone();
    if (removed.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          removed.length == 1
              ? '1 task cleared'
              : '${removed.length} '
                    'tasks cleared',
        ),
        persist: false,
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => todo.restore(removed),
        ),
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
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 0, 0),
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
              IconButton(
                tooltip: 'Open as a note',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.open_in_full, size: 18),
                onPressed: widget.onOpen,
              ),
              Icon(
                folded ? Icons.expand_more : Icons.expand_less,
                semanticLabel: folded ? 'Unfold' : 'Fold',
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
            ] else
              const SizedBox(height: 40),
          ],
        ),
      ),
    );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_celebrating)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                LeapingKancil(width: 88, onDone: _leapDone),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'All done! Kancil is off to the cucumber patch.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        for (final item in shown)
          _TaskRow(
            key: ObjectKey(item),
            item: item,
            onChanged: (checked) => _toggle(item, checked),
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
        if (done > 0 && _lingering.isEmpty && !_celebrating)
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

/// One task: a checkbox and its text, struck through once ticked.
class _TaskRow extends StatelessWidget {
  const _TaskRow({super.key, required this.item, required this.onChanged});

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
