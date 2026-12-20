import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/note.dart';
import '../storage/note_store.dart';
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
    final closed = Completer<void>();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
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
    // Wait for the note's last save so the list shows it.
    await closed.future.timeout(const Duration(seconds: 5), onTimeout: () {});
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final notes = _notes;
    return Scaffold(
      appBar: AppBar(title: const Text('Kancil')),
      body: _error != null && notes == null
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
              itemCount: notes.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, i) =>
                  _NoteTile(note: notes[i], onTap: () => _open(notes[i])),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(Note.empty(), isNew: true),
        icon: const Icon(Icons.add),
        label: const Text('New note'),
      ),
    );
  }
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
            Icon(
              Icons.sticky_note_2_outlined,
              size: 64,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 16),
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
