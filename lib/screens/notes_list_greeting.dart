// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

part of 'notes_list_screen.dart';

/// Kancil greets you at the top of the list.
class _Greeting extends StatelessWidget {
  const _Greeting({
    required this.noteCount,
    this.openTasks = 0,
    this.mascotKey,
    this.hideMascot = false,
    this.mascotAway = false,
    this.onSearch,
    this.onBackup,
    this.below,
  });

  /// Opens the search.
  final VoidCallback? onSearch;

  /// Opens "Back up and restore", or null where there are no backups.
  final VoidCallback? onBackup;

  final int noteCount;

  /// How many to-do tasks are not ticked yet.
  final int openTasks;

  /// Shown inside the greeting, under it: the to-do list.
  final Widget? below;

  /// Fades Kancil out while it's off fetching a deleted note.
  final bool mascotAway;
  final Key? mascotKey;

  /// Keeps Kancil's place but doesn't show it, while it hops in.
  final bool hideMascot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _BlockTop(onSearch: onSearch, onBackup: onBackup),
            Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 12, below == null ? 12 : 4),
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
                            _summary(),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Opacity(
                    key: mascotKey,
                    opacity: hideMascot ? 0 : 1,
                    child: AnimatedOpacity(
                      opacity: mascotAway ? 0 : 1,
                      duration: const Duration(milliseconds: 250),
                      child: const KancilMascot(width: 112),
                    ),
                  ),
                ],
              ),
            ),
            if (below != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: below,
              ),
          ],
        ),
      ),
    );
  }

  /// "You have 3 notes.", or "3 notes · 2 to do" with tasks left.
  String _summary() {
    if (openTasks == 0) {
      return noteCount == 1 ? 'You have 1 note.' : 'You have $noteCount notes.';
    }
    final notes = noteCount == 1 ? '1 note' : '$noteCount notes';
    return '$notes · $openTasks to do';
  }
}

/// The top of the empty home screen, in the greeting's colours: the app's
/// name, a greeting and the to-do list.
class _TodoBlock extends StatelessWidget {
  const _TodoBlock({required this.child, this.onSearch, this.onBackup});

  final Widget child;
  final VoidCallback? onSearch;
  final VoidCallback? onBackup;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _BlockTop(onSearch: onSearch, onBackup: onBackup),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(
                greetingFor(DateTime.now()),
                style: theme.textTheme.titleLarge,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: child,
            ),
          ],
        ),
      ),
    );
  }
}

/// The top row of the greeting: the app's name, the search button and the
/// ⋮ menu with Back up and restore, where backups work, and About Kancil.
class _BlockTop extends StatelessWidget {
  const _BlockTop({this.onSearch, this.onBackup});

  final VoidCallback? onSearch;
  final VoidCallback? onBackup;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 48,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 4, 0),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  'Kancil',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.primary,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ),
            if (onSearch != null)
              IconButton(
                tooltip: 'Search notes',
                icon: const Icon(Icons.search),
                onPressed: onSearch,
              ),
            PopupMenuButton<VoidCallback>(
              tooltip: 'More options',
              icon: const Icon(Icons.more_vert),
              onSelected: (action) => action(),
              itemBuilder: (context) => [
                if (onBackup != null)
                  PopupMenuItem(
                    value: onBackup,
                    child: const ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.backup_outlined),
                      title: Text('Back up and restore'),
                    ),
                  ),
                PopupMenuItem(
                  value: () => showKancilAbout(context),
                  child: const ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.info_outline),
                    title: Text('About Kancil'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({this.mascotKey, this.hideMascot = false, this.top});

  final Key? mascotKey;

  /// Keeps Kancil's place but doesn't show it, while it wakes up.
  final bool hideMascot;

  /// Shown above, such as the to-do card.
  final Widget? top;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = readableSide(constraints.maxWidth);
        return CustomScrollView(
          slivers: [
            if (top != null)
              SliverPadding(
                padding: EdgeInsets.only(
                  top: 4 + MediaQuery.paddingOf(context).top,
                  left: side,
                  right: side,
                ),
                sliver: SliverToBoxAdapter(child: top),
              ),
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Opacity(
                        key: mascotKey,
                        opacity: hideMascot ? 0 : 1,
                        child: const KancilMascot(
                          width: 220,
                          pose: KancilPose.resting,
                        ),
                      ),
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
              ),
            ),
          ],
        );
      },
    );
  }
}
