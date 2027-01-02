// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/block.dart';
import '../models/note.dart';
import '../storage/note_store.dart';
import 'note_editor.dart';

/// The quick to-do list on the home screen, kept saved.
///
/// It is an ordinary note, pinned with [Note.todoPin], whose first
/// checklist holds the tasks, so it stays a readable file that search can
/// find. It is only edited on the home screen. The note is made when the
/// first task is added, or when the empty card is first folded.
///
/// Ticked tasks stay in the note, ticked, until they are cleared.
class QuickTodo extends ChangeNotifier {
  QuickTodo({required this.store, this.onSaveError});

  final NoteStore store;

  /// Called when a save fails. The changes are saved again with the next
  /// change.
  void Function(Object error)? onSaveError;

  NoteEditor? _editor;

  /// The note that holds the tasks, or null before the first one.
  Note? get note => _editor?.note;

  /// Starts showing [note], as read from the store (null if there is none).
  /// Call [flush] first.
  ///
  /// Tasks on the card that [note] lacks stay, at the end of its list:
  /// they were added while the store was being read or written, as in a
  /// restore, which only ever adds tasks to the list.
  void load(Note? note) {
    final before = _editor;
    if (note != null && identical(note, before?.note)) return;
    if (note == null) {
      // A list made while the store was read isn't saved yet: keep it.
      if (before != null && tasks.isNotEmpty) return;
      before?.dispose();
      _editor = null;
      return notifyListeners();
    }
    final have = {for (final t in _tasksIn(note)) t.text.trim()};
    final kept = [
      for (final t in tasks)
        if (!have.contains(t.text.trim())) t,
    ];
    if (before != null && before.note.id != note.id) {
      // Another note takes over: drop this one, and remove it should it
      // have been saved, once a save still running has finished.
      before.markDeleted();
      final gone = before.flush().then((_) => store.delete(before.note.id));
      unawaited(gone.catchError((Object _) {}).whenComplete(before.dispose));
    } else {
      before?.dispose();
    }
    _editor = _editorFor(note);
    if (kept.isEmpty) return notifyListeners();
    kept.forEach(_append);
    _changed();
  }

  NoteEditor _editorFor(Note note) =>
      NoteEditor(store: store, note: note, onSaveError: onSaveError);

  /// The checklist that holds the tasks, if there is one.
  ChecklistBlock? get _list => _listIn(note);

  static ChecklistBlock? _listIn(Note? note) {
    for (final b in note?.blocks ?? const <Block>[]) {
      if (b is ChecklistBlock) return b;
    }
    return null;
  }

  static List<ChecklistItem> _tasksIn(Note? note) => [
    for (final i in _listIn(note)?.items ?? const <ChecklistItem>[])
      if (i.text.trim().isNotEmpty) i,
  ];

  /// Every item of the list, in order, blank ones too.
  List<ChecklistItem> get items => _list?.items ?? const [];

  /// The tasks, ticked or not, without blank lines.
  List<ChecklistItem> get tasks => _tasksIn(note);

  /// The tasks not ticked yet.
  List<ChecklistItem> get open => [
    for (final i in tasks)
      if (!i.checked) i,
  ];

  /// How many tasks are ticked.
  int get doneCount => tasks.where((i) => i.checked).length;

  /// Whether the card shows only its header. Kept in the note's file, so
  /// it stays folded.
  bool get folded => note?.extra['folded'] == true;

  set folded(bool value) {
    if (value == folded) return;
    // Folding the empty card makes the note, to keep the fold.
    if (this.note == null) load(Note.quickTodo());
    final note = this.note!;
    if (value) {
      note.extra['folded'] = true;
    } else {
      note.extra.remove('folded');
    }
    _changed();
  }

  /// Adds a task with [text] at the end of the list, making the note if
  /// there is none yet. Does nothing for blank text.
  ChecklistItem? add(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    if (note == null) load(Note.quickTodo());
    final added = _append(ChecklistItem(text: trimmed));
    _changed();
    return added;
  }

  /// Puts [item] at the end of the note's list, and returns the item that
  /// holds it. A checklist always has an item, so a blank
  /// one at the end takes [item]'s text and tick instead.
  ChecklistItem _append(ChecklistItem item) {
    final list = _list;
    if (list == null) {
      note!.insertBlock(ChecklistBlock(items: [item]));
      return item;
    }
    final last = list.items.last;
    if (last.text.trim().isEmpty && !last.checked) {
      last
        ..text = item.text
        ..checked = item.checked;
      return last;
    }
    list.items.add(item);
    return item;
  }

  /// Ticks [item], or unticks it.
  void setChecked(ChecklistItem item, bool checked) {
    if (item.checked == checked) return;
    item.checked = checked;
    _changed();
  }

  /// Changes the text of [item].
  void setText(ChecklistItem item, String text) {
    if (item.text == text) return;
    item.text = text;
    _changed();
  }

  /// Splits [item] at [offset], as Enter does in a note: the text after it
  /// moves to a new task right below, which is returned. The new task may
  /// be blank until it is typed in.
  ChecklistItem? split(ChecklistItem item, int offset) {
    final list = _list;
    final index = list?.items.indexOf(item) ?? -1;
    if (list == null || index < 0) return null;
    final next = list.splitItem(index, offset);
    _changed();
    return next;
  }

  /// Moves [item] to just [before] another item, or else just [after] one.
  void move(ChecklistItem item, {ChecklistItem? before, ChecklistItem? after}) {
    final items = _list?.items;
    if (items == null || !items.remove(item)) return;
    final target = before ?? after;
    final index = target == null ? -1 : items.indexOf(target);
    if (index < 0) {
      items.add(item);
    } else {
      items.insert(before != null ? index : index + 1, item);
    }
    _changed();
  }

  /// Takes [item] out of the list if its text is blank, with nothing to
  /// undo. Returns whether it did.
  bool removeBlank(ChecklistItem item) {
    if (item.text.trim().isNotEmpty) return false;
    final list = _list;
    final index = list?.items.indexOf(item) ?? -1;
    if (list == null || index < 0) return false;
    // The list's last blank item stays, as every checklist keeps one.
    if (list.items.length == 1) return false;
    list.items.removeAt(index);
    _changed();
    return true;
  }

  /// Takes [item] out of the list. Returns what [restore] needs to put it
  /// back.
  List<(int, ChecklistItem)> remove(ChecklistItem item) {
    final list = _list;
    final index = list?.items.indexOf(item) ?? -1;
    if (list == null || index < 0) return const [];
    list.items.removeAt(index);
    if (list.items.isEmpty) list.items.add(ChecklistItem());
    _changed();
    return [(index, item)];
  }

  /// Takes the ticked tasks out of the list, except those [keep] holds
  /// on to. Returns what [restore] needs to put them back.
  List<(int, ChecklistItem)> clearDone({
    bool Function(ChecklistItem item)? keep,
  }) {
    final list = _list;
    if (list == null) return const [];
    final removed = <(int, ChecklistItem)>[];
    for (var i = 0; i < list.items.length; i++) {
      final item = list.items[i];
      if (item.checked &&
          item.text.trim().isNotEmpty &&
          !(keep?.call(item) ?? false)) {
        removed.add((i, item));
      }
    }
    if (removed.isEmpty) return const [];
    list.items.removeWhere((i) => removed.any((r) => identical(r.$2, i)));
    // A checklist always has at least one item.
    if (list.items.isEmpty) list.items.add(ChecklistItem());
    _changed();
    return removed;
  }

  /// Puts back tasks taken out by [remove] or [clearDone], in their old
  /// places.
  void restore(List<(int, ChecklistItem)> removed) {
    final list = _list;
    if (list == null || removed.isEmpty) return;
    if (list.items.length == 1 && list.items.first.text.trim().isEmpty) {
      list.items.clear();
    }
    for (final (index, item) in removed) {
      list.items.insert(index.clamp(0, list.items.length), item);
    }
    _changed();
  }

  void _changed() {
    _editor?.changed();
    notifyListeners();
  }

  /// Saves any changes now.
  Future<void> flush() => _editor?.flush() ?? Future.value();

  @override
  void dispose() {
    final editor = _editor;
    // Whatever is still waiting gets saved before the editor goes.
    if (editor != null) unawaited(editor.close().whenComplete(editor.dispose));
    super.dispose();
  }
}
