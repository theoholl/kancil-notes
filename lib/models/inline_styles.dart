/// Inline styles, such as bold and italic, over the text of a text block.
///
/// In the note file a text block keeps its text as plain text, so older
/// versions of Kancil and other programs can still read it, and lists its
/// styles as ranges beside it:
///
/// ```json
/// { "type": "text", "text": "Buy milk today",
///   "styles": [{ "style": "bold", "start": 4, "end": 8 }] }
/// ```
///
/// `start` and `end` count UTF-16 code units, the way Dart and JavaScript
/// count string positions; `end` is not included.
library;

/// The styles Kancil knows how to show.
abstract final class InlineStyle {
  static const bold = 'bold';
  static const italic = 'italic';
}

/// One style over the text from [start] up to, not including, [end].
class StyleRange {
  const StyleRange(this.style, this.start, this.end);

  final String style;
  final int start;
  final int end;

  /// Reads a range, or returns null when it is not a usable range.
  static StyleRange? fromJson(Object? json) {
    if (json is! Map) return null;
    final style = json['style'];
    final start = json['start'];
    final end = json['end'];
    if (style is! String || style.isEmpty) return null;
    if (start is! int || end is! int) return null;
    return StyleRange(style, start, end);
  }

  Map<String, dynamic> toJson() => {'style': style, 'start': start, 'end': end};

  @override
  bool operator ==(Object other) =>
      other is StyleRange &&
      other.style == style &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(style, start, end);

  @override
  String toString() => '$style[$start, $end)';
}

/// The styles of every character of a text, kept in step with edits.
///
/// Each character has a set of styles, stored as bits. Styles this version
/// does not know (written by a newer Kancil) get bits too, so they move
/// with the text when it is edited and are written back.
class StyleMap {
  StyleMap._(this._names, this._masks);

  /// No styles over a text of [length] characters.
  StyleMap.plain(int length)
    : this._([], List<int>.filled(length, 0, growable: true));

  /// Builds the map from [ranges] over a text of [length] characters.
  /// Parts of ranges outside the text are ignored.
  factory StyleMap.fromRanges(int length, Iterable<StyleRange> ranges) {
    final map = StyleMap.plain(length);
    for (final r in ranges) {
      final bit = map._bit(r.style);
      final start = r.start.clamp(0, length);
      final end = r.end.clamp(0, length);
      for (var i = start; i < end; i++) {
        map._masks[i] |= bit;
      }
    }
    return map;
  }

  /// Style names, by bit position.
  final List<String> _names;

  /// One bit set per character.
  final List<int> _masks;

  int get length => _masks.length;

  int _bit(String style) {
    var i = _names.indexOf(style);
    if (i < 0) {
      _names.add(style);
      i = _names.length - 1;
    }
    return 1 << i;
  }

  /// The styles of the character at [index].
  Set<String> stylesAt(int index) => _namesOf(_masks[index]);

  Set<String> _namesOf(int mask) => {
    for (var i = 0; i < _names.length; i++)
      if (mask & (1 << i) != 0) _names[i],
  };

  int _maskOf(Set<String> styles) {
    var mask = 0;
    for (final s in styles) {
      mask |= _bit(s);
    }
    return mask;
  }

  /// The styles that text typed at [offset] takes on: those of the
  /// character before it, or of the first character at the very start.
  Set<String> stylesForInsertAt(int offset) {
    if (_masks.isEmpty) return {};
    final i = offset <= 0 ? 0 : (offset - 1).clamp(0, _masks.length - 1);
    return stylesAt(i);
  }

  /// Replaces the characters from [start] to [end] with [count] new ones
  /// that have [styles].
  void replace(int start, int end, int count, Set<String> styles) {
    final mask = _maskOf(styles);
    _masks.replaceRange(start, end, List<int>.filled(count, mask));
  }

  /// Whether every character from [start] to [end] has [style]. False for
  /// an empty range.
  bool allHave(String style, int start, int end) {
    if (start >= end) return false;
    final i = _names.indexOf(style);
    if (i < 0) return false;
    final bit = 1 << i;
    for (var j = start; j < end; j++) {
      if (_masks[j] & bit == 0) return false;
    }
    return true;
  }

  /// Gives every character from [start] to [end] [style], or takes it away.
  void apply(String style, int start, int end, bool on) {
    final bit = _bit(style);
    for (var j = start; j < end; j++) {
      _masks[j] = on ? _masks[j] | bit : _masks[j] & ~bit;
    }
  }

  /// Runs of characters that share the same styles, in order, covering the
  /// whole text.
  Iterable<({int start, int end, Set<String> styles})> get runs sync* {
    var start = 0;
    for (var i = 1; i <= _masks.length; i++) {
      if (i == _masks.length || _masks[i] != _masks[start]) {
        yield (start: start, end: i, styles: _namesOf(_masks[start]));
        start = i;
      }
    }
  }

  /// The styles as ranges, each style's ranges in text order, merged where
  /// they touch.
  List<StyleRange> toRanges() {
    final ranges = <StyleRange>[];
    for (var b = 0; b < _names.length; b++) {
      final bit = 1 << b;
      int? start;
      for (var i = 0; i <= _masks.length; i++) {
        final on = i < _masks.length && _masks[i] & bit != 0;
        if (on && start == null) start = i;
        if (!on && start != null) {
          ranges.add(StyleRange(_names[b], start, i));
          start = null;
        }
      }
    }
    return ranges;
  }
}
