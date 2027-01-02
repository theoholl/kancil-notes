// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import '../models/note.dart';

/// A note found by [searchNotes], with where the words were found.
class SearchHit {
  const SearchHit({
    required this.note,
    required this.titleMatches,
    this.snippet,
    this.snippetMatches = const [],
  });

  final Note note;

  /// Where the words are in the note's `displayTitle`. Always empty for a
  /// note shown as "Untitled", since that placeholder isn't searched.
  final List<(int, int)> titleMatches;

  /// A line of the note's text that has the words in it, shortened to
  /// start near them, or null if only the title has them.
  final String? snippet;

  /// Where the words are in [snippet], as start and end offsets.
  final List<(int, int)> snippetMatches;
}

/// The words of [query], folded for matching. Empty when there are none.
List<String> searchTerms(String query) => [
  for (final word in foldForSearch(query).split(RegExp(r'\s+')))
    if (word.isNotEmpty) word,
];

/// The notes that have every word of [query] in their title or text:
/// paragraphs, checklist items, picture captions and table cells. Case
/// and accents don't matter, and a word may be the start or middle of a
/// longer one.
///
/// Notes with the words in their title come first; otherwise the notes
/// keep their order.
List<SearchHit> searchNotes(Iterable<Note> notes, String query) {
  final terms = searchTerms(query);
  if (terms.isEmpty) return const [];
  final inTitle = <SearchHit>[];
  final inText = <SearchHit>[];
  for (final note in notes) {
    final hit = _match(note, terms);
    if (hit == null) continue;
    (_hasAll(foldForSearch(hit.note.textTitle), terms) ? inTitle : inText).add(
      hit,
    );
  }
  return [...inTitle, ...inText];
}

SearchHit? _match(Note note, List<String> terms) {
  // The "Untitled" placeholder is not something the person wrote, so it
  // is not searched.
  final title = note.textTitle;
  final foldedTitle = foldForSearch(title);
  final lines = [
    for (final block in note.blocks)
      for (final line in block.previewLines)
        if (line.trim().isNotEmpty) line.trim(),
  ];
  final folded = [for (final l in lines) foldForSearch(l)];

  // Every word has to be somewhere in the note.
  for (final term in terms) {
    if (!foldedTitle.contains(term) && !folded.any((l) => l.contains(term))) {
      return null;
    }
  }

  // The line to show: the one with the most of the words, earliest first.
  // A title made from the first line (when the note has no title of its
  // own) is not shown again.
  final skip = note.title.trim().isEmpty ? 1 : 0;
  var best = -1, bestCount = 0;
  for (var i = skip; i < lines.length; i++) {
    final count = terms.where(folded[i].contains).length;
    if (count > bestCount) {
      best = i;
      bestCount = count;
    }
  }
  final titleMatches = _ranges(foldedTitle, terms);
  if (best < 0) {
    return SearchHit(note: note, titleMatches: titleMatches);
  }
  final snippet = _shorten(lines[best], folded[best], terms);
  return SearchHit(
    note: note,
    titleMatches: titleMatches,
    snippet: snippet,
    snippetMatches: _ranges(foldForSearch(snippet), terms),
  );
}

bool _hasAll(String folded, List<String> terms) => terms.every(folded.contains);

/// How much text to keep before the first word, so it doesn't sit at the
/// far end of a long line where it would be cut off.
const _lead = 24;

/// Shortens [line] to start a little before the first of [terms], at a
/// word break, with an ellipsis.
String _shorten(String line, String folded, List<String> terms) {
  var first = folded.length;
  for (final term in terms) {
    final at = folded.indexOf(term);
    if (at >= 0 && at < first) first = at;
  }
  if (first <= _lead) return line;
  var start = first - _lead;
  final space = line.indexOf(' ', start);
  if (space >= 0 && space < first) start = space + 1;
  return '…${line.substring(start)}';
}

/// Every place [terms] occur in [folded], in order, merged where they
/// overlap or touch.
List<(int, int)> _ranges(String folded, List<String> terms) {
  final found = <(int, int)>[];
  for (final term in terms) {
    var at = folded.indexOf(term);
    while (at >= 0) {
      found.add((at, at + term.length));
      at = folded.indexOf(term, at + term.length);
    }
  }
  found.sort((a, b) => a.$1.compareTo(b.$1));
  final merged = <(int, int)>[];
  for (final r in found) {
    // Words next to each other, with only spaces between, are marked as
    // one.
    if (merged.isNotEmpty &&
        (r.$1 <= merged.last.$2 ||
            folded.substring(merged.last.$2, r.$1).trim().isEmpty)) {
      final last = merged.removeLast();
      merged.add((last.$1, r.$2 > last.$2 ? r.$2 : last.$2));
    } else {
      merged.add(r);
    }
  }
  return merged;
}

/// [text] in lower case with accents taken off letters, one character for
/// one, so that offsets in the result are offsets in [text] too.
String foldForSearch(String text) {
  final lower = text.toLowerCase();
  // Lower-casing a few characters (such as İ) changes the length; then
  // offsets would not line up, so fold character by character instead.
  final source = lower.length == text.length
      ? lower
      : String.fromCharCodes([
          for (final c in text.split(''))
            (c.toLowerCase().length == 1 ? c.toLowerCase() : c).codeUnitAt(0),
        ]);
  final out = StringBuffer();
  for (final unit in source.codeUnits) {
    out.writeCharCode(_plain[unit] ?? unit);
  }
  return out.toString();
}

/// Accented lower-case letters and the plain letter each matches.
final Map<int, int> _plain = () {
  const groups = {
    'a': 'àáâãäåāăą',
    'c': 'çćĉċč',
    'd': 'ďđ',
    'e': 'èéêëēĕėęě',
    'g': 'ĝğġģ',
    'h': 'ĥħ',
    'i': 'ìíîïĩīĭįı',
    'j': 'ĵ',
    'k': 'ķ',
    'l': 'ĺļľŀł',
    'n': 'ñńņňŉ',
    'o': 'òóôõöøōŏő',
    'r': 'ŕŗř',
    's': 'śŝşš',
    't': 'ţťŧ',
    'u': 'ùúûüũūŭůűų',
    'w': 'ŵ',
    'y': 'ýÿŷ',
    'z': 'źżž',
  };
  return {
    for (final e in groups.entries)
      for (final c in e.value.codeUnits) c: e.key.codeUnitAt(0),
  };
}();
