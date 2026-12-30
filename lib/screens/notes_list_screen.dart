// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../backup/backup.dart'
    show BackupException, RestoreResult, restoreBackup;
import '../backup/backup_history.dart';
import '../backup/backup_platform.dart';
import '../editing/quick_todo.dart';
import '../models/note.dart';
import '../storage/note_store.dart';
import '../mascot/batik_background.dart';
import '../mascot/kancil_mascot.dart';
import '../mascot/fetch_note_overlay.dart';
import '../mascot/sniffing_kancil.dart';
import '../search/note_search.dart';
import '../widgets/note_preview_text.dart';
import '../widgets/quick_todo_card.dart';
import '../widgets/readable_width.dart';
import '../widgets/system_bars.dart';
import 'about.dart';
import 'backup_screen.dart';
import 'note_screen.dart';
import '../mascot/wake_up_transition.dart';
import '../widgets/undo_bar.dart';
import '../widgets/dates.dart';

part 'notes_list_greeting.dart';
part 'notes_list_tiles.dart';

/// The home screen: every note, most recently changed first.
class NotesListScreen extends StatefulWidget {
  const NotesListScreen({super.key, required this.store, this.backup});

  final NoteStore store;

  /// Saves and opens backup files; null where there are none (the web).
  final BackupPlatform? backup;

  @override
  State<NotesListScreen> createState() => _NotesListScreenState();
}

class _NotesListScreenState extends State<NotesListScreen>
    with TickerProviderStateMixin {
  List<Note>? _notes;

  /// Why the notes could not be read, if they could not.
  Object? _error;

  /// The deleted note that is not gone for good yet, if any.
  _Deletion? _deletion;

  /// How open the deleted note's place in the list is.
  late final _gap = AnimationController(vsync: this, value: 1);

  /// A changed note moving up to the top of the list, if one is: its new
  /// place at the top opens as its old one closes.
  _Move? _move;
  late final _moving = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  final _gapTile = GlobalKey();

  /// Whether Kancil has left the greeting card to fetch a note.
  bool _kancilOut = false;
  final _fetch = GlobalKey<FetchNoteOverlayState>();

  /// True while Kancil wakes up for the first note.
  bool _wakingUp = false;
  final _restingKancil = GlobalKey();
  final _greetingKancil = GlobalKey();

  /// Whether the search field shows in place of the title.
  bool _searching = false;
  final _query = TextEditingController();
  final _searchFocus = FocusNode();

  /// The quick to-do list, shown as a card under the greeting. Its note is
  /// not in [_notes].
  late final _todo = QuickTodo(
    store: widget.store,
    onSaveError: (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Couldn’t save the to-do list')),
      );
    },
  );

  /// Saves the to-do list right away when the user switches apps.
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onInactive: _saveTodo,
      onHide: _saveTodo,
      onPause: _saveTodo,
      onDetach: _saveTodo,
    );
    widget.backup?.fileOpened.addListener(_fileOpened);
    widget.backup?.saveFinished.addListener(_saveFinished);
    unawaited(_start());
  }

  Future<void> _start() async {
    await _reload(withTodo: true);
    // Kancil may have been started to open a file, or restarted while
    // the backup picker was open.
    if (mounted) await _takeFinishedSave();
    if (mounted) await _takeOpenedFile();
  }

  void _saveTodo() => unawaited(_todo.flush());

  @override
  void dispose() {
    widget.backup?.fileOpened.removeListener(_fileOpened);
    widget.backup?.saveFinished.removeListener(_saveFinished);
    _lifecycle.dispose();
    _todo.dispose();
    _gap.dispose();
    _moving.dispose();
    _query.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  /// Whether [id] is the deleted note whose Undo bar shows.
  bool _isPending(String id) => _deletion?.id == id && _deletion!.undoOffered;

  /// Whether [id] is the deleted note that is still in [_notes].
  bool _isInList(String id) => _deletion?.id == id && _deletion!.inList;

  /// Forgets the deletion once its note is neither undoable nor shown.
  void _settle() {
    final d = _deletion;
    if (d != null && !d.undoOffered && !d.inList) _deletion = null;
  }

  /// Reads the notes again. The to-do list is read only [withTodo], when
  /// it may have changed elsewhere; otherwise the card keeps its own.
  Future<void> _reload({bool withTodo = false}) async {
    try {
      final notes = await widget.store.listNotes();
      if (!mounted) return;
      final todos = notes.where((n) => n.isQuickTodo).toList();
      notes.removeWhere((n) => n.isQuickTodo);
      // Should there be more than one, the latest is the list.
      if (withTodo) _todo.load(todos.firstOrNull);
      // A deleted note waiting for its Undo bar to go isn't shown, unless
      // its place in the list is still closing up.
      notes.removeWhere((n) => _isPending(n.id) && !_isInList(n.id));
      setState(() {
        _notes = inListOrder(notes);
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _open(Note note, {bool isNew = false}) async {
    if (note.isQuickTodo) return _showTodo();
    // A deleted note waiting for its Undo bar to go doesn't open again.
    if (_deletion?.id == note.id) return;
    final before = isNew ? null : encodeNote(note);
    final wasEmpty = _notes?.isEmpty ?? false;
    final closed = Completer<void>();
    final deleted = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        // On Android the page slides in as a still picture of its first
        // frame. A new note puts the cursor in its first block, and that
        // block's tint, its title bar actions and the formatting bar only
        // show a frame or two later, so they would pop in once the page
        // settles. Drawn live, they fade in with the page instead.
        allowSnapshotting: !isNew,
        builder: (_) => NoteScreen(
          store: widget.store,
          note: note,
          isNew: isNew,
          onClosed: () {
            if (!closed.isCompleted) closed.complete();
          },
          onShare: _shareNote,
        ),
      ),
    );
    // The note screen saves only once its closing animation has finished.
    // Show the outcome now, so the list is already right as it slides back
    // into view, then read the notes again once the save is done.
    if (!mounted) return;
    // The first note gets a little welcome, played once the note screen has
    // fully closed (when its save is done) so that it can be seen.
    final firstNote =
        wasEmpty &&
        deleted != true &&
        !note.isBlank &&
        !MediaQuery.disableAnimationsOf(context);
    // A new note deleted before anything was written in it just goes.
    final withUndo = deleted == true && !(isNew && note.isBlank);
    if (withUndo) {
      _markDeleted(note);
    } else if (!firstNote) {
      _showLocally(
        note,
        deleted: deleted == true,
        changed: before == null || encodeNote(note) != before,
        isNew: isNew,
      );
    }
    await closed.future.timeout(const Duration(seconds: 5), onTimeout: () {});
    if (mounted) await _playMove();
    if (firstNote && mounted && (_notes?.isEmpty ?? false)) {
      setState(() {
        _notes = [note];
        _wakingUp = true;
      });
    }
    await _reload();
    if (withUndo) unawaited(_carryAway(note));
    // Every note is saved now, so pictures of deleted image blocks or
    // notes can go. Not after a timeout, when the save may still be due.
    if (closed.isCompleted) unawaited(_removeUnusedImages());
  }

  /// Shows the to-do card, unfolded, for a search hit on it: the list
  /// is only ever edited there.
  void _showTodo() {
    _endSearch();
    _todo.folded = false;
  }

  Future<void> _removeUnusedImages() async {
    try {
      await widget.store.removeUnusedImages();
    } catch (_) {
      // Only tidying up; try again next time.
    }
  }

  /// Keeps [note] in the list for now, so it can fold up there once the
  /// note screen has closed, and waits for the Undo bar before removing its
  /// file.
  void _markDeleted(Note note) {
    final notes = _notes;
    if (notes == null) return;
    // Only one note can be undone at a time.
    final earlier = _deletion;
    if (earlier != null && earlier.undoOffered) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      unawaited(_deleteForGood(earlier.id));
    }
    setState(() {
      if (earlier != null && earlier.inList) {
        notes.removeWhere((n) => n.id == earlier.id);
      }
      if (!notes.any((n) => n.id == note.id)) notes.insert(0, note);
      _deletion = _Deletion(note);
      _gap.value = 1;
    });
    // Without motion, it just goes.
    if (MediaQuery.disableAnimationsOf(context)) _takeOut(note.id);
  }

  /// Shows the Undo bar for [note], and folds it up for Kancil to carry
  /// away.
  Future<void> _carryAway(Note note) async {
    final id = note.id;
    if (!_isPending(id) || !mounted) return;
    final bar = showUndoBar(context, 'Note deleted', () => _undo(note));
    unawaited(
      bar.closed.then((_) {
        if (_isPending(id)) unawaited(_deleteForGood(id));
      }),
    );

    final tile = MediaQuery.disableAnimationsOf(context) ? null : _tileRect();
    if (tile == null) {
      _takeOut(id);
      return;
    }
    setState(() {
      _deletion!.paperOut = true;
      _kancilOut = true;
    });
    // Once the note has creased into a square, the notes below move up.
    unawaited(
      Future.delayed(const Duration(milliseconds: 280), () {
        if (mounted && _isInList(id) && _isPending(id)) {
          _gap.animateTo(
            0,
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeInOut,
          );
        }
      }),
    );
    await _fetch.currentState?.carryAway(tile);
    if (mounted && _isInList(id) && _isPending(id)) _takeOut(id);
  }

  /// Takes the deleted note out of the list, remembering its place.
  void _takeOut(String id) {
    final notes = _notes;
    if (notes == null) return;
    final d = _deletion;
    if (d == null || d.id != id) return;
    setState(() {
      final i = notes.indexWhere((n) => n.id == id);
      if (i >= 0) {
        d.index = i;
        notes.removeAt(i);
      }
      d
        ..inList = false
        ..paperOut = false;
      _gap.value = 1;
      _settle();
    });
  }

  /// Brings the deleted [note] back to its place.
  Future<void> _undo(Note note) async {
    final id = note.id;
    final notes = _notes;
    final d = _deletion;
    if (!_isPending(id) || notes == null || d == null) return;
    final animate = !MediaQuery.disableAnimationsOf(context);
    setState(() {
      d.undoOffered = false;
      if (!notes.any((n) => n.id == id)) {
        notes.insert(math.min(d.index, notes.length), note);
        d
          ..inList = true
          ..paperOut = true;
        _gap.value = 0;
      }
    });
    Rect? tile;
    if (animate && _isInList(id)) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !_isInList(id)) return;
      tile = _tileRect();
    }
    final fetch = _fetch.currentState;
    if (tile != null && fetch != null) {
      setState(() => _kancilOut = true);
      // The note's place opens as its paper rises back up.
      await fetch.bringBack(
        tile,
        onRise: () => _gap.animateTo(
          1,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeInOut,
        ),
      );
    }
    if (!mounted || !_isInList(id)) return;
    setState(() {
      _deletion = null;
      _gap.value = 1;
    });
  }

  /// Removes the note's file for good, and its pictures if no other note
  /// uses them.
  Future<void> _deleteForGood(String id) async {
    final d = _deletion;
    if (d != null && d.id == id) {
      d.undoOffered = false;
      _settle();
    }
    try {
      await widget.store.delete(id);
    } catch (_) {
      // It stays; it will be listed again next time.
      return;
    }
    await _removeUnusedImages();
  }

  /// Where the closing note's tile is, over the list.
  Rect? _tileRect() {
    final tile = _gapTile.currentContext?.findRenderObject() as RenderBox?;
    final over = _fetch.currentContext?.findRenderObject() as RenderBox?;
    if (tile == null || over == null || !tile.attached) return null;
    final rect = tile.localToGlobal(Offset.zero, ancestor: over) & tile.size;
    // Not if it's scrolled out of sight.
    return rect.overlaps(Offset.zero & over.size) ? rect : null;
  }

  /// Updates the list in memory after [note] was closed: a deleted note
  /// goes away, a changed one moves to the top of its part of the list, one
  /// pinned or unpinned moves to its new part, and a new blank one is not
  /// kept.
  void _showLocally(
    Note note, {
    required bool deleted,
    required bool changed,
    bool pinChanged = false,
    required bool isNew,
  }) {
    final notes = _notes;
    if (notes == null || (!deleted && !changed && !pinChanged)) return;
    setState(() {
      final from = notes.indexWhere((n) => n.id == note.id);
      notes.removeWhere((n) => n.id == note.id);
      if (deleted || (isNew && note.isBlank)) return;
      if (changed) note.updated = DateTime.now();
      final to = listPlaceFor(note, notes);
      notes.insert(to, note);
      // A note that moves up is shown in both places until the note screen
      // has closed, then slides up: see [_playMove].
      if (from > to && !MediaQuery.disableAnimationsOf(context)) {
        _move = _Move(note.id, from);
        _moving.value = 0;
      }
    });
  }

  /// Pins [note] to the top of the list, or unpins it, from its tile.
  Future<void> _togglePin(Note note) async {
    note.pinned = note.isPinnedToTop ? null : Note.topPin;
    _showLocally(
      note,
      deleted: false,
      changed: false,
      pinChanged: true,
      isNew: false,
    );
    unawaited(_playMove());
    try {
      await widget.store.save(note);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Couldn’t save the note')));
    }
  }

  /// Offers to pin or unpin [note], or to delete it, after a long press on
  /// its tile.
  Future<void> _showNoteActions(Note note) async {
    final pinned = note.isPinnedToTop;
    final action = await showModalBottomSheet<_NoteAction>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(
                  pinned ? Icons.push_pin_outlined : Icons.push_pin,
                ),
                title: Text(pinned ? 'Unpin' : 'Pin to top'),
                onTap: () => Navigator.of(context).pop(_NoteAction.pin),
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Delete'),
                onTap: () => Navigator.of(context).pop(_NoteAction.delete),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    switch (action) {
      case _NoteAction.pin:
        await _togglePin(note);
      case _NoteAction.delete:
        await _deleteFromList(note);
      case null:
        break;
    }
  }

  /// Deletes [note] from its tile, just as from the note screen: Kancil
  /// carries it away, and the Undo bar brings it back.
  Future<void> _deleteFromList(Note note) async {
    // A note can't be deleted while its own deletion is still undoable.
    if (_deletion?.id == note.id) return;
    _markDeleted(note);
    // Its tile takes its closing key on the next frame, where Kancil finds
    // it.
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) await _carryAway(note);
  }

  /// Closes the moved note's old place as its new one at the top opens.
  Future<void> _playMove() async {
    final move = _move;
    if (move == null) return;
    // A plain TickerFuture never completes if the move is cut short (by a
    // pin or another move), which would leave the caller waiting forever.
    try {
      await _moving.animateTo(1, curve: Curves.easeInOut).orCancel;
    } on TickerCanceled {
      return;
    }
    if (mounted && identical(_move, move)) setState(() => _move = null);
  }

  Widget _content(List<Note>? notes) {
    return _error != null && notes == null
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                'Could not read your notes.\n$_error',
                textAlign: TextAlign.center,
              ),
            ),
          )
        : notes == null
        ? const Center(child: CircularProgressIndicator())
        : notes.isEmpty
        ? _EmptyState(
            mascotKey: _restingKancil,
            top: _TodoBlock(
              onSearch: _onSearch,
              onBackup: _onBackup,
              child: _todoCard(),
            ),
          )
        : _list(notes);
  }

  Widget _todoCard() => QuickTodoCard(todo: _todo);

  Widget _list(List<Note> notes, {bool hideMascot = false}) {
    final move = _move;
    // While a note moves up, its old place stays as a copy that closes.
    final moveFrom = move == null ? -1 : move.from;
    // The pinned notes come first under their own label, then the others
    // under "Notes". Each row is a label or a note's index, with the moving
    // note's old place as -1.
    final rows = <Object>[];
    bool? pinnedPart;
    for (var i = 0; i < notes.length; i++) {
      if (moveFrom >= 0 && i == moveFrom + 1) rows.add(-1);
      final pinned = notes[i].isPinnedToTop;
      if (pinned != pinnedPart) {
        rows.add(pinned ? 'Pinned' : 'Notes');
        pinnedPart = pinned;
      }
      rows.add(i);
    }
    if (moveFrom >= 0 && moveFrom + 1 >= notes.length) rows.add(-1);
    return LayoutBuilder(
      builder: (context, constraints) => _listView(
        notes,
        rows,
        readableSide(constraints.maxWidth),
        hideMascot,
      ),
    );
  }

  /// The list's [rows], with [side] room left on each side so that it
  /// isn't too wide.
  Widget _listView(
    List<Note> notes,
    List<Object> rows,
    double side,
    bool hideMascot,
  ) {
    final move = _move;
    return ListView.builder(
      padding: EdgeInsets.only(
        top: MediaQuery.paddingOf(context).top,
        bottom: 96,
        left: side,
        right: side,
      ),
      // The greeting with the to-do list comes first, then the labels and
      // one tile per note.
      itemCount: rows.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return ListenableBuilder(
            listenable: _todo,
            builder: (context, _) => _Greeting(
              noteCount: notes.where((n) => !_isPending(n.id)).length,
              openTasks: _todo.open.length,
              mascotKey: _greetingKancil,
              hideMascot: hideMascot,
              mascotAway: _kancilOut,
              onSearch: _onSearch,
              onBackup: _onBackup,
              below: _todoCard(),
            ),
          );
        }
        final row = rows[i - 1];
        if (row is String) return _SectionLabel(row, key: ValueKey(row));
        if (row == -1) {
          final note = notes.firstWhere((n) => n.id == move!.id);
          return SizeTransition(
            key: ValueKey('${note.id}-old'),
            sizeFactor: ReverseAnimation(_moving),
            alignment: Alignment.topCenter,
            child: _NoteTile(note: note, onTap: () => _open(note)),
          );
        }
        final note = notes[row as int];
        final closing = _isInList(note.id);
        final Widget tile = _NoteTile(
          key: closing ? _gapTile : null,
          note: note,
          onTap: () => _open(note),
          onLongPress: () => _showNoteActions(note),
        );
        if (move != null && move.id == note.id) {
          return SizeTransition(
            key: ValueKey(note.id),
            sizeFactor: _moving,
            alignment: Alignment.bottomCenter,
            child: tile,
          );
        }
        if (!closing) return KeyedSubtree(key: ValueKey(note.id), child: tile);
        // While its place closes (or opens again for Undo), the tile can't
        // be tapped: it may not be shown, and it is the deleted note.
        return SizeTransition(
          key: ValueKey(note.id),
          sizeFactor: _gap,
          alignment: Alignment.topCenter,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: Opacity(opacity: _deletion!.paperOut ? 0 : 1, child: tile),
            ),
          ),
        );
      },
    );
  }

  /// Which of [_content]'s states is showing, so a change between them
  /// cross-fades instead of jumping.
  String _state(List<Note>? notes) => _error != null && notes == null
      ? 'error'
      : notes == null
      ? 'loading'
      : notes.isEmpty
      ? 'empty'
      : 'list';

  Widget _body(List<Note>? notes) {
    if (_wakingUp && notes != null && notes.isNotEmpty) {
      return WakeUpTransition(
        fromKey: _restingKancil,
        toKey: _greetingKancil,
        emptyState: ({required hideMascot}) => _EmptyState(
          mascotKey: _restingKancil,
          hideMascot: hideMascot,
          top: _TodoBlock(
            onSearch: _onSearch,
            onBackup: _onBackup,
            child: _todoCard(),
          ),
        ),
        list: ({required hideMascot}) => _list(notes, hideMascot: hideMascot),
        onDone: () => setState(() => _wakingUp = false),
      );
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: KeyedSubtree(key: ValueKey(_state(notes)), child: _content(notes)),
    );
  }

  void _startSearch() {
    // The welcome is cut short: the list is there when the search closes.
    setState(() {
      _searching = true;
      _wakingUp = false;
    });
    _searchFocus.requestFocus();
  }

  void _endSearch() {
    _query.clear();
    _searchFocus.unfocus();
    setState(() => _searching = false);
  }

  /// Starts a search from the button in the greeting. The button is always
  /// there, even on a first start with nothing to search yet, so the home
  /// screen looks the same whether or not there are notes.
  VoidCallback get _onSearch => _startSearch;

  /// Opens "Back up and restore", where the platform has backups.
  VoidCallback? get _onBackup =>
      widget.backup == null ? null : () => unawaited(_openBackup());

  Future<void> _openBackup() async {
    final platform = widget.backup;
    if (platform == null) return;
    // The backup should hold the To do list as it is on screen.
    await _todo.flush();
    if (!mounted) return;
    final wasEmpty = _notes?.isEmpty ?? false;
    final result = await Navigator.of(context).push<RestoreResult>(
      MaterialPageRoute<RestoreResult>(
        builder: (_) => BackupScreen(store: widget.store, platform: platform),
      ),
    );
    if (!mounted) return;
    // A restore that failed halfway closes without a result, but keeps
    // the notes restored so far: show them too.
    final animate = !MediaQuery.disableAnimationsOf(context);
    await _reload(withTodo: true);
    if (result == null || !mounted) return;
    // Notes coming back to an empty list get the same welcome as a first
    // note.
    if (wasEmpty &&
        animate &&
        result.sharedNote == null &&
        (_notes?.isNotEmpty ?? false)) {
      setState(() => _wakingUp = true);
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(restoreMessage(result))));
    final shared = result.sharedNote;
    if (shared != null) unawaited(_open(shared));
  }

  /// Shares [note] as a Kancil file, where the platform can.
  Future<void> Function(Note note)? get _shareNote {
    final platform = widget.backup;
    if (platform == null) return null;
    return (note) => platform.shareNote(widget.store, note);
  }

  void _fileOpened() => unawaited(_takeOpenedFile());

  /// True while a file opened from another app is being added.
  bool _takingFile = false;

  /// Adds the Kancil file another app opened Kancil with, if one is
  /// waiting, once the person agrees: a shared note as a new note, which
  /// then opens, or a backup as a restore.
  Future<void> _takeOpenedFile() async {
    final platform = widget.backup;
    if (platform == null || _takingFile) return;
    _takingFile = true;
    OpenedBackup? opened;
    try {
      // Back to the list first. An open note saves as it closes.
      Navigator.of(context).popUntil((route) => route.isFirst);
      await _todo.flush();
      try {
        opened = await platform.takeOpenedFile();
      } on BackupException catch (e) {
        if (mounted) await showBackupProblem(context, e);
        return;
      } catch (_) {
        if (mounted) _say('Couldn’t open the file');
        return;
      }
      if (opened == null || !mounted) return;
      final backup = opened.backup;
      final go = await showModalBottomSheet<bool>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => RestoreSheet(backup: backup),
      );
      if (go != true || !mounted) return;
      final wasEmpty = _notes?.isEmpty ?? false;
      RestoreResult result;
      try {
        result = await restoreBackup(widget.store, backup);
      } catch (_) {
        if (mounted) {
          _say(
            backup.isSharedNote
                ? 'Couldn’t add the note'
                : 'Couldn’t restore every note. The notes restored so far '
                      'are kept.',
          );
          await _reload(withTodo: true);
        }
        return;
      }
      if (!mounted) return;
      await _reload(withTodo: true);
      if (!mounted) return;
      _say(restoreMessage(result));
      final note = result.sharedNote;
      if (note != null) {
        unawaited(_open(note));
      } else if (wasEmpty &&
          !MediaQuery.disableAnimationsOf(context) &&
          (_notes?.isNotEmpty ?? false)) {
        setState(() => _wakingUp = true);
      }
    } finally {
      await opened?.close();
      _takingFile = false;
    }
  }

  void _saveFinished() => unawaited(_takeFinishedSave());

  /// Says how a backup save went that Android finished after restarting
  /// Kancil while the picker was open, if one is waiting.
  Future<void> _takeFinishedSave() async {
    final platform = widget.backup;
    if (platform == null) return;
    final now = DateTime.now();
    SavedBackup? saved;
    try {
      saved = await platform.takeFinishedSave();
    } catch (_) {
      if (mounted) _say('Couldn’t save the backup');
      return;
    }
    if (saved == null) return;
    // As Back up and restore does; only that screen's "Last backup" line
    // would be out of date if this fails.
    unawaited(
      LastBackup(at: now, place: saved.place).write().catchError((_) {}),
    );
    if (mounted) _say('Backup saved');
  }

  void _say(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// The search field. Otherwise there is no title bar: the app's name and
  /// the search button are at the top of the greeting.
  PreferredSizeWidget _searchBar() {
    return AppBar(
      leading: IconButton(
        tooltip: 'Close search',
        icon: const Icon(Icons.arrow_back),
        onPressed: _endSearch,
      ),
      title: TextField(
        key: const Key('search-field'),
        controller: _query,
        focusNode: _searchFocus,
        autofocus: true,
        textInputAction: TextInputAction.search,
        decoration: const InputDecoration(
          hintText: 'Search notes',
          border: InputBorder.none,
        ),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        if (_query.text.isNotEmpty)
          IconButton(
            tooltip: 'Clear search',
            icon: const Icon(Icons.close),
            onPressed: () {
              _query.clear();
              _searchFocus.requestFocus();
              setState(() {});
            },
          ),
      ],
    );
  }

  /// The notes found for the search field's words: every note while it's
  /// empty, and Kancil sniffing around when nothing matches.
  Widget _searchBody(List<Note> notes) {
    final todo = _todo.note;
    final shown = sortByUpdated([
      for (final n in notes)
        if (!_isPending(n.id) && !_isInList(n.id)) n,
      // The to-do list is found too, once it has tasks.
      if (todo != null && _todo.tasks.isNotEmpty) todo,
    ]);
    final query = _query.text;
    final Widget child;
    final String state;
    if (searchTerms(query).isEmpty) {
      state = 'search-all';
      child = _ReadableList(
        top: 8,
        itemCount: shown.length,
        itemBuilder: (context, i) => _NoteTile(
          key: ValueKey(shown[i].id),
          note: shown[i],
          onTap: () => _open(shown[i]),
        ),
      );
    } else {
      final hits = searchNotes(shown, query);
      if (hits.isEmpty) {
        state = 'search-none';
        child = _NoMatches(query: query.trim());
      } else {
        state = 'search-hits';
        child = _ReadableList(
          itemCount: hits.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) return _HitCount(count: hits.length);
            final hit = hits[i - 1];
            return _SearchHitTile(
              key: ValueKey(hit.note.id),
              hit: hit,
              onTap: () => _open(hit.note),
            );
          },
        );
      }
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: KeyedSubtree(key: ValueKey(state), child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    final notes = _notes;
    return PopScope(
      canPop: !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _endSearch();
      },
      child: _scaffold(notes),
    );
  }

  Widget _scaffold(List<Note>? notes) {
    final searching = _searching && notes != null;
    final scaffold = Scaffold(
      appBar: _searching ? _searchBar() : null,
      body: Stack(
        children: [
          const Positioned.fill(child: BatikBackground()),
          Positioned.fill(
            child: searching
                ? _searchBody(notes)
                // The list starts below the status bar but scrolls up
                // under it, where the scrim lets it show through.
                : SafeArea(top: false, bottom: false, child: _body(notes)),
          ),
          if (!_searching) const StatusBarScrim(),
          // Kancil keeps out of the search: hidden there, but still on its
          // way, so it is gone or back home when the search closes.
          Positioned.fill(
            child: Visibility(
              visible: !_searching,
              maintainState: true,
              maintainAnimation: true,
              child: FetchNoteOverlay(
                key: _fetch,
                onIdle: () {
                  if (mounted) setState(() => _kancilOut = false);
                },
              ),
            ),
          ),
        ],
      ),
      floatingActionButtonLocation: const ReadableEndFloatFabLocation(),
      floatingActionButton: _searching
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _open(Note.empty(), isNew: true),
              icon: const Icon(Icons.add),
              label: const Text('New note'),
            ),
    );
    // There is no title bar here to set the status bar's icons.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemBarsStyle(Theme.of(context).brightness),
      child: scaffold,
    );
  }
}

/// What a long press on a note's tile can do.
enum _NoteAction { pin, delete }

/// A deleted note that is not gone for good yet: its Undo bar shows, or
/// its tile is still in the list while its place closes up (or opens again
/// for Undo), or both.
class _Deletion {
  _Deletion(this.note);

  final Note note;
  String get id => note.id;

  /// Whether its Undo bar shows. The note's file is removed only once the
  /// bar has gone without Undo being tapped.
  bool undoOffered = true;

  /// Whether its tile is still in the list.
  bool inList = true;

  /// Whether its paper is out of the list, with Kancil.
  bool paperOut = false;

  /// Where it was in the list, for Undo.
  int index = 0;
}

/// A note moving up to the top of the list, from its place [from].
class _Move {
  _Move(this.id, this.from);

  final String id;
  final int from;
}
