// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

import 'package:material_ui/material_ui.dart';

import '../models/note_preview.dart';

/// A note's preview in the notes list: one line per block, with empty
/// boxes before open tasks, bullets before bullet lines and table rows
/// kept apart.
///
/// Icons are drawn as letters of the icon font, so that they wrap and are
/// cut off with an ellipsis like the words around them.
class NotePreviewText extends StatelessWidget {
  const NotePreviewText(this.lines, {super.key, this.maxLines = 2});

  final List<PreviewLine> lines;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final base = DefaultTextStyle.of(context).style;
    final faint = TextStyle(color: colors.outline);
    final spans = <InlineSpan>[];
    for (final line in lines) {
      if (spans.isNotEmpty) spans.add(const TextSpan(text: '\n'));
      PreviewPart? last;
      for (final part in line.parts) {
        if (last != null) {
          spans.add(switch ((last, part)) {
            (PreviewRow(), PreviewRow()) => TextSpan(
              text: '  |  ',
              style: faint,
            ),
            _ => const TextSpan(text: '   '),
          });
        }
        spans.addAll(_spans(part, base, colors, faint));
        last = part;
      }
    }
    return Text.rich(
      TextSpan(children: spans),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      semanticsLabel: lines.map((l) => l.plain).join('\n'),
    );
  }

  List<InlineSpan> _spans(
    PreviewPart part,
    TextStyle base,
    ColorScheme colors,
    TextStyle faint,
  ) {
    TextSpan icon(IconData data, Color color) => TextSpan(
      text: String.fromCharCode(data.codePoint),
      style: TextStyle(
        fontFamily: data.fontFamily,
        package: data.fontPackage,
        color: color,
        // A little larger than the text, as a checkbox looks beside it.
        fontSize: (base.fontSize ?? 14) * 1.15,
        height: 1,
      ),
    );
    return switch (part) {
      PreviewText(:final text) => [TextSpan(text: text)],
      PreviewBullet(:final text) => [
        TextSpan(
          text: '• ',
          style: TextStyle(color: colors.primary),
        ),
        TextSpan(text: text),
      ],
      PreviewTask(:final text) => [
        icon(Icons.check_box_outline_blank, colors.onSurfaceVariant),
        TextSpan(text: ' $text'),
      ],
      PreviewProgress() => [
        icon(Icons.check_box, colors.primary),
        TextSpan(
          text: ' ${part.label}',
          style: TextStyle(color: colors.primary, fontWeight: FontWeight.w500),
        ),
      ],
      PreviewRow(:final cells, :final header) => [
        for (var i = 0; i < cells.length; i++) ...[
          if (i > 0) TextSpan(text: ' · ', style: faint),
          TextSpan(
            text: cells[i],
            style: header ? const TextStyle(fontWeight: FontWeight.w600) : null,
          ),
        ],
      ],
    };
  }
}
