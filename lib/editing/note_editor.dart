// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/block.dart';
import '../models/note.dart';
import '../storage/note_store.dart';

/// Edits one note and keeps it saved.
///
/// Changes are saved shortly after the last one, and once more when the
/// editor is closed. Saves run one at a time, in order, so a slow save is
/// never overtaken by a later one. A new note that is still blank is not
/// kept, and a note from a newer Kancil is never written.
///
/// Changes to the list of blocks (adding, removing, moving) notify
/// listeners. Edits inside a block only call [changed], which saves without
/// notifying, so typing does not rebuild the whole note.
class NoteEditor extends ChangeNotifier {
  NoteEditor({
    required this.store,
    required this.note,
    this.isNew = false,
    this.onSaveError,
  }) : _everSaved = !isNew;

  final NoteStore store;
  final Note note;

  /// Whether the note was just made, and is not in the store yet.
  final bool isNew;

  /// Called when a save fails. The changes are kept and saved again with
  /// the next change, or when the editor closes.
  void Function(Object error)? onSaveError;

  /// How long to wait after the last change before saving.
  static const saveDelay = Duration(milliseconds: 600);

  Timer? _timer;
  bool _dirty = false;
  bool _touched = false;
  bool _everSaved;
  bool _deleted = false;
  bool _closed = false;

  /// The save that runs now, or the last one. Each new save waits for it.
  Future<void> _saving = Future.value();

  List<Block> get blocks => note.blocks;

  /// Whether changes are saved. A note written by a newer Kancil is shown
  /// but never written, so this version cannot damage it.
  bool get canSave => !note.isFromNewerVersion;

  /// Records a change and saves it soon. A change that isn't to what the
  /// note says, such as pinning it, does not [touch] its edited time.
  void changed({bool touch = true}) {
    _dirty = true;
    _touched |= touch;
    _timer?.cancel();
    if (!_closed) _timer = Timer(saveDelay, () => unawaited(flush()));
  }

  /// Saves now, after any save that is still running.
  Future<void> flush() {
    _timer?.cancel();
    return _saving = _saving.then((_) => _save());
  }

  Future<void> _save() async {
    if (_deleted) return;
    try {
      if (isNew && note.isBlank) {
        // Don't keep a new note that is still empty; remove it if it was
        // saved while the user was typing.
        if (_everSaved) {
          _everSaved = false;
          await store.delete(note.id);
        }
        return;
      }
      if (!_dirty || !canSave) return;
      _dirty = false;
      if (_touched) note.updated = DateTime.now();
      _touched = false;
      _everSaved = true;
      await store.save(note);
    } catch (error) {
      // Keep the changes so the next save tries again.
      _dirty = true;
      onSaveError?.call(error);
    }
  }

  /// Saves for the last time. Later changes are not saved.
  Future<void> close() {
    _closed = true;
    return flush();
  }

  /// Stops saving, because the note is being deleted. Call [flush] first
  /// so that undoing the delete brings back the latest edits.
  void markDeleted() {
    _timer?.cancel();
    _deleted = true;
  }

  /// The block with [id], or null.
  Block? blockById(String? id) {
    if (id == null) return null;
    for (final b in blocks) {
      if (b.id == id) return b;
    }
    return null;
  }

  void setTitle(String title) {
    note.title = title;
    changed();
  }

  /// Puts [block] at [index] (the end by default).
  T insertBlock<T extends Block>(T block, [int? index]) {
    note.insertBlock(block, index);
    _structureChanged();
    return block;
  }

  /// Takes [block] out of the note. Returns its old place, for undo, or -1
  /// if it was not there.
  int removeBlock(Block block) {
    final index = note.removeBlock(block.id);
    if (index >= 0) _structureChanged();
    return index;
  }

  /// Moves the block at [from] so that it ends up at [to].
  void moveBlock(int from, int to) {
    if (from == to) return;
    note.moveBlock(from, to);
    _structureChanged();
  }

  /// Adds [images] to the end of [block].
  void addImages(ImageBlock block, List<ImageItem> images) {
    if (images.isEmpty) return;
    block.images.addAll(images);
    _structureChanged();
  }

  void _structureChanged() {
    changed();
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
