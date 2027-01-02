// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

/// What a note shows under its title in the notes list.
///
/// Each block that has text gives one [PreviewLine], made of parts that
/// keep what kind of text they are: a checklist shows its open tasks with
/// empty boxes and how many are done, a table shows its rows apart, and a
/// bullet list keeps its bullets. The list draws these with icons; [plain]
/// gives the same as text, for screen readers and tests.
library;

import 'block.dart';
import 'bullets.dart';

/// One piece of a preview line.
sealed class PreviewPart {
  const PreviewPart();
}

/// Ordinary text: a paragraph, or a picture's caption.
class PreviewText extends PreviewPart {
  const PreviewText(this.text);
  final String text;
}

/// A line of a bullet list, without its bullet.
class PreviewBullet extends PreviewPart {
  const PreviewBullet(this.text);
  final String text;
}

/// A checklist task that is not done yet.
class PreviewTask extends PreviewPart {
  const PreviewTask(this.text);
  final String text;
}

/// How many of a checklist's tasks are done, such as "1 of 3 done".
class PreviewProgress extends PreviewPart {
  const PreviewProgress(this.done, this.total);
  final int done;
  final int total;

  bool get allDone => done == total;

  String get label => allDone
      ? (total == 1 ? 'Done' : 'All $total done')
      : '$done of $total done';
}

/// A table row with text, its empty cells left out.
class PreviewRow extends PreviewPart {
  const PreviewRow(this.cells, {this.header = false});
  final List<String> cells;

  /// Whether this is the table's header row.
  final bool header;
}

/// What one block shows in the preview.
class PreviewLine {
  const PreviewLine(this.parts);
  final List<PreviewPart> parts;

  /// Whether the line is only text and bullets, as a text block's is.
  bool get isProse =>
      parts.every((p) => p is PreviewText || p is PreviewBullet);

  /// This line, then [next] run on after it.
  PreviewLine followedBy(PreviewLine next) {
    final first = parts.last, second = next.parts.first;
    if (first is PreviewText && second is PreviewText) {
      return PreviewLine([
        ...parts.take(parts.length - 1),
        PreviewText('${first.text} ${second.text}'),
        ...next.parts.skip(1),
      ]);
    }
    return PreviewLine([...parts, ...next.parts]);
  }

  /// The line as text, such as "1 of 3 done · Kecap manis, Limes".
  String get plain {
    final out = StringBuffer();
    PreviewPart? last;
    for (final part in parts) {
      if (last != null) {
        out.write(switch ((last, part)) {
          (PreviewProgress(), _) => ' · ',
          (PreviewTask(), PreviewTask()) => ', ',
          (PreviewRow(), PreviewRow()) => ' | ',
          _ => ' ',
        });
      }
      out.write(switch (part) {
        PreviewText(:final text) || PreviewTask(:final text) => text,
        PreviewBullet(:final text) => '$bulletMarker$text',
        PreviewProgress() => part.label,
        PreviewRow(:final cells) => cells.join(' · '),
      });
      last = part;
    }
    return out.toString();
  }
}

/// The preview of [block], or null if it shows nothing. The line at
/// [skip] in [Block.previewLines] is left out, because it is already shown
/// as the note's title.
PreviewLine? previewOf(Block block, {int skip = -1}) {
  final parts = <PreviewPart>[];
  switch (block) {
    case TextBlock(:final text):
      final lines = text.split('\n');
      for (var i = 0; i < lines.length; i++) {
        if (i == skip) continue;
        final line = lines[i];
        final words = _tidy(withoutBullet(line));
        if (words.isEmpty) continue;
        final bullet = line.startsWith(bulletMarker);
        // Paragraph lines run on, as they would in a sentence.
        final last = bullet ? null : parts.lastOrNull;
        if (last is PreviewText) {
          parts.last = PreviewText('${last.text} $words');
        } else {
          parts.add(bullet ? PreviewBullet(words) : PreviewText(words));
        }
      }
    case ChecklistBlock(:final items):
      final filled = items.where((i) => i.text.trim().isNotEmpty).toList();
      final done = filled.where((i) => i.checked).length;
      // Only worth saying once something is done.
      if (done > 0) parts.add(PreviewProgress(done, filled.length));
      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        if (i == skip || item.checked) continue;
        final words = _tidy(item.text);
        if (words.isNotEmpty) parts.add(PreviewTask(words));
      }
    case TableBlock(:final rows, :final header):
      // [skip] counts rows with text, as [TableBlock.previewLines] does.
      var line = 0;
      for (var r = 0; r < rows.length; r++) {
        final cells = [
          for (final c in rows[r])
            if (_tidy(c) case final words when words.isNotEmpty) words,
        ];
        if (cells.isEmpty) continue;
        if (line++ == skip) continue;
        parts.add(PreviewRow(cells, header: header && r == 0));
      }
    case ImageBlock() || UnknownBlock():
      var i = 0;
      for (final line in block.previewLines) {
        final words = _tidy(line);
        if (i++ != skip && words.isNotEmpty) parts.add(PreviewText(words));
      }
  }
  return parts.isEmpty ? null : PreviewLine(parts);
}

String _tidy(String text) => text.trim().replaceAll(RegExp(r'\s+'), ' ');
