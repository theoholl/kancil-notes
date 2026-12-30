// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

/// Bullet lists inside a text block.
///
/// A bullet is not stored apart from the text: a line of a text block that
/// starts with [bulletMarker] is a bullet line. The note file stays plain
/// text that older versions of Kancil and other programs show as it is:
///
/// ```json
/// { "type": "text",
///   "text": "Before getting started, we need to\n\n• clean up\n• get feedback" }
/// ```
///
/// There is one level of bullets, without indenting.
library;

/// The start of every bullet line: a bullet and one space.
const bulletMarker = '• ';

/// How many characters [bulletMarker] has.
const bulletMarkerLength = bulletMarker.length;

/// Where the line holding [offset] starts in [text].
int lineStartAt(String text, int offset) {
  final at = offset.clamp(0, text.length);
  return at == 0 ? 0 : text.lastIndexOf('\n', at - 1) + 1;
}

/// Where the line holding [offset] ends in [text], before its line break.
int lineEndAt(String text, int offset) {
  final i = text.indexOf('\n', offset.clamp(0, text.length));
  return i < 0 ? text.length : i;
}

/// Whether the line starting at [lineStart] is a bullet line.
bool isBulletAt(String text, int lineStart) =>
    text.startsWith(bulletMarker, lineStart);

/// Whether the character at [index] is part of a bullet line's marker.
bool isInMarker(String text, int index) {
  if (index < 0 || index >= text.length) return false;
  final start = lineStartAt(text, index);
  return index < start + bulletMarkerLength && isBulletAt(text, start);
}

/// The starts of the bullet lines of [text], in order.
Iterable<int> bulletLineStarts(String text) sync* {
  var start = 0;
  while (true) {
    if (isBulletAt(text, start)) yield start;
    final next = text.indexOf('\n', start);
    if (next < 0) return;
    start = next + 1;
  }
}

/// The starts of the lines that the text from [start] to [end] touches. A
/// selection that ends at the very start of a line does not touch it.
List<int> lineStartsBetween(String text, int start, int end) {
  final starts = [lineStartAt(text, start)];
  var i = text.indexOf('\n', starts.first);
  while (i >= 0 && i + 1 < end) {
    starts.add(i + 1);
    i = text.indexOf('\n', i + 1);
  }
  return starts;
}

/// [line] without its bullet, for previews and titles.
String withoutBullet(String line) =>
    line.startsWith(bulletMarker) ? line.substring(bulletMarkerLength) : line;
