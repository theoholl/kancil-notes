// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

/// Inline styles, such as bold and italic, over the text of a text block.
///
/// In the note file a text block keeps its text as plain text, so older
/// versions of Kancil and other programs can still read it, and lists its
/// styles as ranges beside it:
///
/// ```json
/// { "type": "text", "text": "Buy milk today",
///   "styles": [{ "style": "bold", "start": 4, "end": 8 },
///              { "style": "link", "start": 9, "end": 14,
///                "url": "https://example.com" }] }
/// ```
///
/// `start` and `end` count UTF-16 code units, the way Dart and JavaScript
/// count string positions; `end` is not included.
library;

/// The styles Kancil knows how to show.
abstract final class InlineStyle {
  static const bold = 'bold';
  static const italic = 'italic';
  static const link = 'link';

  /// A link to [url] as one style key. Links to different addresses are
  /// different styles, so two links side by side stay apart.
  static String linkTo(String url) => _joinKey(link, url);

  /// The address of a style key made by [linkTo], or null.
  static String? urlOf(String key) =>
      key.startsWith('$link$_keySeparator') ? _splitKey(key).url : null;
}

/// What comes between a style and its address in a style key. Style keys
/// are made only by [_joinKey] and read only by [_splitKey].
const _keySeparator = '\n';

/// A style and its address as one key: `'<style>\n<url>'`.
String _joinKey(String style, String url) => '$style$_keySeparator$url';

/// The style and address of a key made by [_joinKey]. A key with no
/// address is the style alone.
({String style, String? url}) _splitKey(String key) {
  final i = key.indexOf(_keySeparator);
  return i < 0
      ? (style: key, url: null)
      : (style: key.substring(0, i), url: key.substring(i + 1));
}

/// One style over the text from [start] up to, not including, [end]. A
/// link also has its [url].
class StyleRange {
  const StyleRange(this.style, this.start, this.end, {this.url});

  final String style;
  final int start;
  final int end;
  final String? url;

  /// This range's style as one key, which includes a link's address.
  String get key => url == null ? style : _joinKey(style, url!);

  /// The range for a style [key] made by [StyleRange.key].
  factory StyleRange.fromKey(String key, int start, int end) {
    final (:style, :url) = _splitKey(key);
    return StyleRange(style, start, end, url: url);
  }

  /// Reads a range, or returns null when it is not a usable range.
  static StyleRange? fromJson(Object? json) {
    if (json is! Map) return null;
    final style = json['style'];
    final start = json['start'];
    final end = json['end'];
    if (style is! String || style.isEmpty) return null;
    if (start is! int || end is! int) return null;
    final url = json['url'];
    if (url != null && url is! String) return null;
    if (style == InlineStyle.link && (url is! String || url.isEmpty)) {
      return null;
    }
    return StyleRange(style, start, end, url: url as String?);
  }

  Map<String, dynamic> toJson() => {
    'style': style,
    'start': start,
    'end': end,
    'url': ?url,
  };

  @override
  bool operator ==(Object other) =>
      other is StyleRange &&
      other.style == style &&
      other.start == start &&
      other.end == end &&
      other.url == url;

  @override
  int get hashCode => Object.hash(style, start, end, url);

  @override
  String toString() => '$style[$start, $end)${url == null ? '' : ' $url'}';
}

/// The styles of every character of a text, kept in step with edits.
///
/// Styles are named by key (see [StyleRange.key]). Each character points to
/// one shared, unchangeable set of keys, so runs of text with the same
/// styles cost little. Styles this version does not know (written by a
/// newer Kancil) are kept the same way, so they move with the text when it
/// is edited and are written back.
class StyleMap {
  /// No styles over a text of [length] characters.
  StyleMap.plain(int length)
    : _chars = List.filled(length, _none, growable: true),
      _shared = {};

  /// Builds the map from [ranges] over a text of [length] characters.
  /// Parts of ranges outside the text are ignored.
  factory StyleMap.fromRanges(int length, Iterable<StyleRange> ranges) {
    final map = StyleMap.plain(length);
    for (final r in ranges) {
      map.apply(r.key, r.start.clamp(0, length), r.end.clamp(0, length), true);
    }
    return map;
  }

  StyleMap._copy(StyleMap other)
    : _chars = List.of(other._chars),
      _shared = other._shared;

  /// A copy that can be changed without changing this map.
  StyleMap copy() => StyleMap._copy(this);

  static const Set<String> _none = {};

  /// The styles of each character. The sets are shared and never changed.
  final List<Set<String>> _chars;

  /// Shared sets, so equal sets are the same object. Copies share it too.
  final Map<String, Set<String>> _shared;

  Set<String> _share(Set<String> styles) {
    if (styles.isEmpty) return _none;
    final id = (styles.toList()..sort()).join('\u0000');
    return _shared.putIfAbsent(id, () => Set.unmodifiable(styles));
  }

  int get length => _chars.length;

  /// The styles of the character at [index].
  Set<String> stylesAt(int index) => _chars[index];

  /// The styles that text typed at [offset] takes on: those of the
  /// character before it, or of the first character at the very start.
  Set<String> stylesForInsertAt(int offset) {
    if (_chars.isEmpty) return _none;
    final i = offset <= 0 ? 0 : (offset - 1).clamp(0, _chars.length - 1);
    return _chars[i];
  }

  /// Replaces the characters from [start] to [end] with [count] new ones
  /// that have [styles].
  void replace(int start, int end, int count, Set<String> styles) {
    _chars.replaceRange(start, end, List.filled(count, _share(styles)));
  }

  /// Whether every character from [start] to [end] has [style]. False for
  /// an empty range.
  bool allHave(String style, int start, int end) {
    if (start >= end) return false;
    for (var j = start; j < end; j++) {
      if (!_chars[j].contains(style)) return false;
    }
    return true;
  }

  /// Gives every character from [start] to [end] [style], or takes it away.
  void apply(String style, int start, int end, bool on) {
    for (var j = start; j < end; j++) {
      final styles = _chars[j];
      if (styles.contains(style) == on) continue;
      _chars[j] = _share(
        on ? {...styles, style} : ({...styles}..remove(style)),
      );
    }
  }

  /// Takes every link off the characters from [start] to [end].
  void removeLinks(int start, int end) {
    for (var j = start; j < end; j++) {
      final styles = _chars[j];
      if (styles.any((s) => InlineStyle.urlOf(s) != null)) {
        _chars[j] = _share({
          for (final s in styles)
            if (InlineStyle.urlOf(s) == null) s,
        });
      }
    }
  }

  /// The whole stretch of text around [index] that has the style [key].
  ({int start, int end}) extentOf(String key, int index) {
    var start = index;
    while (start > 0 && _chars[start - 1].contains(key)) {
      start--;
    }
    var end = index;
    while (end < _chars.length && _chars[end].contains(key)) {
      end++;
    }
    return (start: start, end: end);
  }

  /// Runs of characters that share the same styles, in order, covering the
  /// whole text.
  Iterable<({int start, int end, Set<String> styles})> get runs sync* {
    var start = 0;
    for (var i = 1; i <= _chars.length; i++) {
      if (i == _chars.length || !identical(_chars[i], _chars[start])) {
        yield (start: start, end: i, styles: _chars[start]);
        start = i;
      }
    }
  }

  /// The styles as ranges, merged where they touch: by style in the order
  /// each first appears, then by position.
  List<StyleRange> toRanges() {
    final order = <String>[];
    final open = <String, int>{};
    final done = <String, List<StyleRange>>{};
    for (var i = 0; i <= _chars.length; i++) {
      final here = i < _chars.length ? _chars[i] : _none;
      for (final key in open.keys.toList()) {
        if (!here.contains(key)) {
          done[key]!.add(StyleRange.fromKey(key, open.remove(key)!, i));
        }
      }
      for (final key in here) {
        if (open.containsKey(key)) continue;
        open[key] = i;
        if (!done.containsKey(key)) {
          order.add(key);
          done[key] = [];
        }
      }
    }
    return [for (final key in order) ...done[key]!];
  }
}
