import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/note.dart';
import '../storage/note_store.dart';
import '../widgets/batik_background.dart';
import '../widgets/kancil_mascot.dart';
import 'note_screen.dart';

/// The home screen: every note, most recently changed first.
class NotesListScreen extends StatefulWidget {
  const NotesListScreen({super.key, required this.store});

  final NoteStore store;

  @override
  State<NotesListScreen> createState() => _NotesListScreenState();
}

class _NotesListScreenState extends State<NotesListScreen> {
  List<Note>? _notes;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Object? _error;

  Future<void> _reload() async {
    try {
      final notes = await widget.store.listNotes();
      if (!mounted) return;
      setState(() {
        _notes = notes;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _open(Note note, {bool isNew = false}) async {
    final before = isNew ? null : encodeNote(note);
    final closed = Completer<void>();
    final deleted = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => NoteScreen(
          store: widget.store,
          note: note,
          isNew: isNew,
          onClosed: () {
            if (!closed.isCompleted) closed.complete();
          },
        ),
      ),
    );
    // The note screen saves only once its closing animation has finished.
    // Show the outcome now, so the list is already right as it slides back
    // into view, then read the notes again once the save is done.
    if (mounted) {
      _showLocally(
        note,
        deleted: deleted == true,
        changed: before == null || encodeNote(note) != before,
        isNew: isNew,
      );
    }
    await closed.future.timeout(const Duration(seconds: 5), onTimeout: () {});
    await _reload();
  }

  /// Updates the list in memory after [note] was closed: a deleted note
  /// goes away, a changed one moves to the top, and a new blank one is not
  /// kept.
  void _showLocally(
    Note note, {
    required bool deleted,
    required bool changed,
    required bool isNew,
  }) {
    final notes = _notes;
    if (notes == null || (!deleted && !changed)) return;
    setState(() {
      notes.removeWhere((n) => n.id == note.id);
      if (deleted || (isNew && note.isBlank)) return;
      note.updated = DateTime.now();
      notes.insert(0, note);
    });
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
        ? const _EmptyState()
        : ListView.separated(
            padding: const EdgeInsets.only(bottom: 96),
            // The greeting comes first, then one tile per note.
            itemCount: notes.length + 1,
            separatorBuilder: (_, i) =>
                i == 0 ? const SizedBox.shrink() : const Divider(height: 1),
            itemBuilder: (context, i) => i == 0
                ? _Greeting(noteCount: notes.length)
                : _NoteTile(
                    note: notes[i - 1],
                    onTap: () => _open(notes[i - 1]),
                  ),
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
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: KeyedSubtree(key: ValueKey(_state(notes)), child: _content(notes)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final notes = _notes;
    return Scaffold(
      appBar: AppBar(title: const Text('Kancil')),
      body: Stack(
        children: [
          const Positioned.fill(child: BatikBackground()),
          Positioned.fill(child: _body(notes)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(Note.empty(), isNew: true),
        icon: const Icon(Icons.add),
        label: const Text('New note'),
      ),
    );
  }
}

/// Kancil greets you at the top of the list.
class _Greeting extends StatelessWidget {
  const _Greeting({required this.noteCount});

  final int noteCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        greetingFor(DateTime.now()),
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        noteCount == 1
                            ? 'You have 1 note.'
                            : 'You have $noteCount notes.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const KancilMascot(width: 112),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Good morning", "Good afternoon" or "Good evening" for the given time.
String greetingFor(DateTime time) {
  if (time.hour >= 5 && time.hour < 12) return 'Good morning';
  if (time.hour >= 12 && time.hour < 18) return 'Good afternoon';
  return 'Good evening';
}

class _NoteTile extends StatelessWidget {
  const _NoteTile({required this.note, required this.onTap});

  final Note note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final preview = note.preview;
    return ListTile(
      title: Text(
        note.displayTitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: preview.isEmpty
          ? null
          : Text(preview, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: Text(
        formatShortDate(note.updated),
        style: Theme.of(context).textTheme.bodySmall,
      ),
      onTap: onTap,
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const KancilMascot(width: 220, pose: KancilPose.resting),
            const SizedBox(height: 24),
            Text('No notes yet', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              'Tap “New note” to write your first one.',
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "14:05" for today, "3 Mar" for this year, "3 Mar 2025" otherwise.
String formatShortDate(DateTime time, {DateTime? now}) {
  now ??= DateTime.now();
  if (time.year == now.year && time.month == now.month && time.day == now.day) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }
  final dayMonth = '${time.day} ${_months[time.month - 1]}';
  return time.year == now.year ? dayMonth : '$dayMonth ${time.year}';
}
