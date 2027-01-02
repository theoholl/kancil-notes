// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

part of 'notes_list_screen.dart';

/// A small heading over a part of the list, such as "Notes".
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 4, 32, 8),
      child: Text(
        text,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// A note's tile: a rounded card on the list's 16-pixel edges.
class _TileFrame extends StatelessWidget {
  const _TileFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

class _NoteTile extends StatelessWidget {
  const _NoteTile({
    super.key,
    required this.note,
    required this.onTap,
    this.onLongPress,
  });

  final Note note;
  final VoidCallback onTap;

  /// Offers to pin or unpin the note.
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final preview = note.richPreview;
    return _TileFrame(
      child: ListTile(
        title: Text(
          note.displayTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: preview.isEmpty ? null : NotePreviewText(preview),
        trailing: Text(
          formatShortDate(note.updated),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        onTap: onTap,
        onLongPress: onLongPress,
      ),
    );
  }
}

/// How many notes a search found, above them.
class _HitCount extends StatelessWidget {
  const _HitCount({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 12, 32, 8),
      child: Text(
        count == 1 ? '1 note' : '$count notes',
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// A note a search found: its title and the line with the words in it,
/// with the words marked.
class _SearchHitTile extends StatelessWidget {
  const _SearchHitTile({super.key, required this.hit, required this.onTap});

  final SearchHit hit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final mark = TextStyle(
      fontWeight: FontWeight.w700,
      color: colors.onPrimaryContainer,
      backgroundColor: colors.primaryContainer,
    );
    final note = hit.note;
    final snippet = hit.snippet;
    final preview = note.richPreview;
    return _TileFrame(
      child: ListTile(
        title: Text.rich(
          highlighted(note.displayTitle, hit.titleMatches, mark),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: snippet != null
            ? Text.rich(
                highlighted(snippet, hit.snippetMatches, mark),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              )
            : preview.isEmpty
            ? null
            : NotePreviewText(preview),
        trailing: Text(
          formatShortDate(note.updated),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        onTap: onTap,
      ),
    );
  }
}

/// [text] with the parts in [ranges] drawn in [mark].
TextSpan highlighted(String text, List<(int, int)> ranges, TextStyle mark) {
  final spans = <TextSpan>[];
  var at = 0;
  for (final (start, end) in ranges) {
    if (start < at || end > text.length) continue;
    if (start > at) spans.add(TextSpan(text: text.substring(at, start)));
    spans.add(TextSpan(text: text.substring(start, end), style: mark));
    at = end;
  }
  if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
  return TextSpan(children: spans);
}

/// What a search that found nothing shows: Kancil sniffing around.
class _NoMatches extends StatelessWidget {
  const _NoMatches({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Align(
      alignment: const Alignment(0, -0.4),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SniffingKancil(width: 260),
            const SizedBox(height: 24),
            Text(
              'No notes match “$query”',
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Kancil sniffed through every title, paragraph, checklist '
              'and table, but found nothing.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// A list of found notes, kept to a readable width in the middle of a wide
/// screen.
class _ReadableList extends StatelessWidget {
  const _ReadableList({
    this.top = 0,
    required this.itemCount,
    required this.itemBuilder,
  });

  final double top;
  final int itemCount;
  final NullableIndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final side = readableSide(constraints.maxWidth);
      return ListView.builder(
        padding: EdgeInsets.fromLTRB(side, top, side, 32),
        itemCount: itemCount,
        itemBuilder: itemBuilder,
      );
    },
  );
}
