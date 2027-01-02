// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../widgets/readable_width.dart';
import '../backup/backup.dart';
import '../backup/backup_history.dart';
import '../backup/backup_platform.dart';
import '../mascot/batik_background.dart';
import '../mascot/kancil_mascot.dart';
import '../storage/note_store.dart';
import '../widgets/dates.dart';

/// Saves every note in one backup file, or adds the notes from one.
///
/// Closes with the [RestoreResult] once a backup was restored, so the home
/// screen can read the notes again and say what came back.
class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key, required this.store, required this.platform});

  final NoteStore store;
  final BackupPlatform platform;

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

enum _Busy { no, saving, opening, restoring }

class _BackupScreenState extends State<BackupScreen> {
  BackupContents? _contents;
  LastBackup? _last;
  bool _lastRead = false;
  _Busy _busy = _Busy.no;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final last = await LastBackup.read().catchError((_) => null);
    if (mounted) {
      setState(() {
        _last = last;
        _lastRead = true;
      });
    }
    try {
      final contents = await describeStore(widget.store);
      if (mounted) setState(() => _contents = contents);
    } catch (_) {
      // The counts are only a help; saving reads the notes again.
    }
  }

  Future<void> _save() async {
    setState(() => _busy = _Busy.saving);
    final now = DateTime.now();
    try {
      final saved = await widget.platform.save(
        widget.store,
        fileName: backupFileName(now),
      );
      if (saved == null || !mounted) return;
      final last = LastBackup(at: now, place: saved.place);
      setState(() => _last = last);
      _say(context, 'Backup saved');
      // The file is saved either way; only the "Last backup" line would
      // be out of date next time.
      unawaited(last.write().catchError((_) {}));
    } catch (_) {
      if (mounted) _say(context, 'Couldn’t save the backup');
    } finally {
      if (mounted) setState(() => _busy = _Busy.no);
    }
  }

  Future<void> _restore() => openAndRestore(
    context,
    canPickAnother: true,
    open: () async {
      // Reading a large file takes a while: keep the buttons off
      // meanwhile, so a second tap can't open a second picker.
      setState(() => _busy = _Busy.opening);
      try {
        return await widget.platform.open();
      } finally {
        if (mounted) setState(() => _busy = _Busy.no);
      }
    },
    restore: (backup) async {
      setState(() => _busy = _Busy.restoring);
      try {
        final result = await restoreBackup(widget.store, backup);
        if (mounted) Navigator.of(context).pop(result);
      } catch (_) {
        if (mounted) {
          setState(() => _busy = _Busy.no);
          _say(
            context,
            'Couldn’t restore every note. The notes restored so far are kept.',
          );
          unawaited(_load());
        }
      }
    },
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final busy = _busy != _Busy.no;
    return PopScope(
      // Leaving halfway through a restore would hide how it ended.
      canPop: _busy != _Busy.restoring,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          leading: Center(
            child: IconButton.filledTonal(
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              style: IconButton.styleFrom(
                backgroundColor: colors.surfaceContainerHigh,
                foregroundColor: colors.onSurface,
              ),
              icon: const Icon(Icons.arrow_back),
              onPressed: _busy == _Busy.restoring
                  ? null
                  : () => Navigator.of(context).maybePop(),
            ),
          ),
        ),
        body: Stack(
          children: [
            const Positioned.fill(child: BatikBackground()),
            LayoutBuilder(
              builder: (context, constraints) {
                final side = 16 + readableSide(constraints.maxWidth - 32);
                return ListView(
                  padding: EdgeInsets.fromLTRB(side, 0, side, 32),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
                      child: Semantics(
                        header: true,
                        child: Text(
                          'Back up and restore',
                          style: theme.textTheme.headlineMedium,
                        ),
                      ),
                    ),
                    _Card(
                      color: colors.surfaceContainerHigh,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: _ContentsSummary(_contents)),
                              const SizedBox(width: 8),
                              const ExcludeSemantics(
                                child: KancilMascot(width: 104),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: busy ? null : _save,
                            icon: _busy == _Busy.saving
                                ? const _Spinner()
                                : const Icon(Icons.save_outlined),
                            label: Text(
                              _busy == _Busy.saving
                                  ? 'Saving…'
                                  : 'Save a backup',
                            ),
                          ),
                          const SizedBox(height: 16),
                          Divider(height: 1, color: colors.outlineVariant),
                          const SizedBox(height: 12),
                          _LastBackupLine(last: _last, known: _lastRead),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _Card(
                      color: colors.surfaceContainerLowest,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              'Restore',
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Add the notes from a Kancil backup file. Nothing on '
                            'this phone is deleted.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 16),
                          OutlinedButton.icon(
                            onPressed: busy ? null : _restore,
                            icon: _busy == _Busy.restoring
                                ? const _Spinner()
                                : const Icon(Icons.folder_open_outlined),
                            label: Text(
                              _busy == _Busy.restoring
                                  ? 'Restoring…'
                                  : 'Open a backup file',
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
                      child: Text(
                        'Keep the file somewhere that is not this phone, such as '
                        'a cloud drive, a computer or a USB stick. Inside is a '
                        'plain zip of your notes as readable JSON files, with '
                        'their pictures.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Padding(padding: const EdgeInsets.all(20), child: child),
  );
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 18,
    child: CircularProgressIndicator(strokeWidth: 2),
  );
}

/// "12 notes", "34 pictures", "Your To do list", "About 18 MB".
class _ContentsSummary extends StatelessWidget {
  const _ContentsSummary(this.contents);

  final BackupContents? contents;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      height: 1.5,
    );
    final c = contents;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Everything in one file',
            style: theme.textTheme.titleMedium,
          ),
        ),
        const SizedBox(height: 4),
        if (c == null)
          Text('Counting your notes…', style: muted)
        else ...[
          Text(countOf(c.notes, 'note'), style: muted),
          Text(countOf(c.pictures, 'picture'), style: muted),
          if (c.todoTasks != null) Text('Your To do list', style: muted),
          if (c.bytes != null) Text(formatSize(c.bytes!), style: muted),
        ],
      ],
    );
  }
}

class _LastBackupLine extends StatelessWidget {
  const _LastBackupLine({required this.last, required this.known});

  final LastBackup? last;
  final bool known;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final last = this.last;
    final muted = theme.colorScheme.onSurfaceVariant;
    return Row(
      children: [
        Icon(
          last == null ? Icons.history : Icons.check_circle_outline,
          size: 20,
          color: last == null ? muted : const Color(0xFF3F6A2A),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            !known
                ? ''
                : last == null
                ? 'No backup yet'
                : lastBackupLabel(last.at, last.place),
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
        ),
      ],
    );
  }
}

/// Asks before restoring, and says what the backup holds.
class RestoreSheet extends StatelessWidget {
  const RestoreSheet({super.key, required this.backup});

  final Backup backup;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final contents = backup.contents;
    final created = backup.created;
    Widget fact(IconData icon, String text, [String? trailing]) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 22, color: colors.primary),
          const SizedBox(width: 16),
          Expanded(child: Text(text, style: theme.textTheme.bodyLarge)),
          if (trailing != null)
            Text(
              trailing,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
    final shared = backup.sharedNote;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                !backup.isSharedNote
                    ? 'Restore this backup?'
                    : shared == null
                    ? 'This file has no note'
                    : 'Add “${shared.displayTitle}” to your notes?',
                style: theme.textTheme.headlineSmall,
              ),
            ),
            const SizedBox(height: 12),
            if (backup.isSharedNote) ...[
              if (shared != null)
                fact(
                  Icons.image_outlined,
                  contents.pictures == 0
                      ? 'No pictures'
                      : countOf(contents.pictures, 'picture'),
                ),
              if (backup.unreadableNotes > 0)
                fact(
                  Icons.warning_amber_outlined,
                  'The note can’t be read. It may be damaged.',
                ),
            ] else ...[
              if (created != null)
                fact(Icons.event_outlined, 'Saved ${formatDateTime(created)}'),
              fact(Icons.description_outlined, countOf(contents.notes, 'note')),
              fact(Icons.image_outlined, countOf(contents.pictures, 'picture')),
              if (contents.todoTasks != null)
                fact(
                  Icons.checklist,
                  'To do list',
                  countOf(contents.todoTasks!, 'task'),
                ),
              if (backup.unreadableNotes > 0)
                fact(
                  Icons.warning_amber_outlined,
                  '${countOf(backup.unreadableNotes, 'note')} can’t be read '
                  'and will be skipped',
                ),
            ],
            const SizedBox(height: 12),
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  backup.isSharedNote
                      ? 'It is added as a new note, even if you already have '
                            'a copy. Nothing on this phone changes.'
                      : 'Nothing on this phone is deleted. If a note is on '
                            'both, Kancil keeps the copy changed last. To do '
                            'tasks are added to yours.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Cancel'),
                ),
                if (!backup.isSharedNote || shared != null)
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    child: Text(backup.isSharedNote ? 'Add note' : 'Restore'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The steps of adding a Kancil file, the same from Back up and restore
/// as for a file another app opened Kancil with: reads the file with
/// [open], saying why if it can't; asks with a [RestoreSheet]; and once
/// the person agrees, hands it to [restore]. The file is closed at the
/// end either way.
///
/// With [canPickAnother], a file Kancil can't read offers to pick another,
/// which starts again.
Future<void> openAndRestore(
  BuildContext context, {
  required Future<OpenedBackup?> Function() open,
  required Future<void> Function(Backup backup) restore,
  bool canPickAnother = false,
}) async {
  OpenedBackup? opened;
  try {
    opened = await open();
  } on BackupException catch (e) {
    if (!context.mounted) return;
    final again = await showBackupProblem(
      context,
      e,
      canPickAnother: canPickAnother,
    );
    if (again == true && context.mounted) {
      unawaited(
        openAndRestore(
          context,
          open: open,
          restore: restore,
          canPickAnother: canPickAnother,
        ),
      );
    }
    return;
  } catch (_) {
    if (context.mounted) _say(context, 'Couldn’t open the file');
    return;
  }
  if (opened == null) return;
  try {
    if (!context.mounted) return;
    final backup = opened.backup;
    final go = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => RestoreSheet(backup: backup),
    );
    if (go == true && context.mounted) await restore(backup);
  } finally {
    await opened.close();
  }
}

void _say(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Says why a file can't be restored or added. With [canPickAnother], it
/// offers to pick another file, and answers true if the person wants to.
Future<bool?> showBackupProblem(
  BuildContext context,
  BackupException e, {
  bool canPickAnother = false,
}) {
  final newer = e.problem == BackupProblem.newerVersion;
  final name = e.fileName == null ? 'This file' : '“${e.fileName}”';
  return showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      // Centred, so the dialog doesn't stretch the drawing.
      icon: const Center(
        child: ExcludeSemantics(child: KancilMascot(width: 96)),
      ),
      title: Text(
        newer ? 'Update Kancil first' : 'Kancil can’t read this file',
      ),
      content: Text(
        newer
            ? 'This file was made by a newer version of Kancil. Update '
                  'Kancil on this phone, then open the file again.'
            : '$name isn’t a Kancil file, or it is damaged. Nothing on '
                  'this phone was changed.',
      ),
      actions: [
        if (!newer && canPickAnother)
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Choose another file'),
          ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

/// "1 note", "12 notes".
String countOf(int n, String thing) => n == 1 ? '1 $thing' : '$n ${thing}s';

/// "About 18 MB", or "Under 1 MB".
String formatSize(int bytes) {
  const mb = 1024 * 1024;
  if (bytes < mb) return 'Under 1 MB';
  return 'About ${(bytes / mb).round()} MB';
}

String _clock(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// "today at 18:20", "yesterday at 09:05", "on 3 Nov at 18:20".
String formatDateTime(DateTime t, {DateTime? now}) {
  now ??= DateTime.now();
  if (_sameDay(t, now)) return 'today at ${_clock(t)}';
  // The day before by the calendar, not 24 hours back, which is wrong
  // around a daylight saving change.
  if (_sameDay(t, DateTime(now.year, now.month, now.day - 1))) {
    return 'yesterday at ${_clock(t)}';
  }
  return 'on ${formatShortDate(t, now: now)} at ${_clock(t)}';
}

/// "Last backup today at 18:20, in Drive".
String lastBackupLabel(DateTime at, String? place, {DateTime? now}) {
  final when = 'Last backup ${formatDateTime(at, now: now)}';
  return place == null ? when : '$when, in $place';
}

/// What the home screen says once a backup was restored.
String restoreMessage(RestoreResult r) {
  final problems = <String>[
    if (r.missingPictures > 0)
      '${countOf(r.missingPictures, 'picture')} couldn’t be restored',
    if (r.unreadableNotes > 0)
      '${countOf(r.unreadableNotes, 'note')} couldn’t be read',
  ];
  final shared = r.sharedNote;
  if (shared != null) {
    final added = '“${shared.displayTitle}” added to your notes';
    return problems.isEmpty ? added : '$added. ${problems.join(', ')}.';
  }
  final parts = <String>[];
  if (r.restored > 0) {
    parts.add('${countOf(r.restored, 'note')} restored');
  }
  if (r.todoRestored) parts.add('To do list restored');
  if (r.tasksAdded > 0) {
    parts.add('${countOf(r.tasksAdded, 'task')} added to To do');
  }
  var message = parts.isNotEmpty
      ? parts.join(' · ')
      : r.alreadyHere > 0
      ? 'Every note was already here'
      : 'The backup has no notes';
  if (problems.isNotEmpty) message += '. ${problems.join(', ')}.';
  return message;
}
