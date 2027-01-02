// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:material_ui/material_ui.dart';

import '../../models/bullets.dart';
import '../../models/inline_styles.dart';

/// A text controller that also knows which parts of the text are bold or
/// italic, keeps that in step as the text is edited, and shows it.
///
/// Typed text takes on the styles of the character before it, except that
/// a link only grows when typing inside it, not at its ends. After [toggle]
/// with no text selected, the next typed text uses the toggled styles
/// instead, until the cursor moves.
///
/// Pasting a web address over selected text links that text instead of
/// replacing it.
///
/// Lines that start with [bulletMarker] are bullet lines (see
/// `bullets.dart`), and the controller keeps them working like a list:
/// typing `- ` at the start of a line makes a bullet, Enter on a bullet
/// starts the next one or, on an empty bullet, ends the list, Backspace
/// just after a bullet takes it away, and the cursor never stops inside
/// one. All of this follows the text as it changes, rather than key
/// presses, because phone keyboards rarely send those.
class StyledTextController extends TextEditingController {
  StyledTextController({String text = '', List<StyleRange> styles = const []})
    : _styles = StyleMap.fromRanges(text.length, styles),
      super(text: text) {
    _remember();
  }

  StyleMap _styles;

  /// The styles of recent texts, newest last, so that undo (which puts an
  /// earlier text back in one go) brings back their styles too.
  final Map<String, StyleMap> _history = {};
  static const _historySize = 50;

  void _remember() {
    _history.remove(text);
    _history[text] = _styles.copy();
    if (_history.length > _historySize) _history.remove(_history.keys.first);
  }

  /// Styles for the next typed text, set by [toggle] at a cursor.
  Set<String>? _pending;

  /// Goes up whenever the text or its styles change, but not when only the
  /// selection moves.
  int get revision => _revision;
  int _revision = 0;

  /// The styles as ranges, for saving.
  List<StyleRange> get styleRanges => _styles.toRanges();

  @override
  set value(TextEditingValue value) {
    final old = super.value;
    final newValue = value.text != old.text
        ? _followBulletRules(old, value)
        : value.selection != old.selection
        ? _keepCursorOutOfMarker(old, value)
        : value;
    final pastedUrl = _pastedUrl(old, newValue);
    if (pastedUrl != null) {
      final sel = old.selection;
      _linkStyles(sel.start, sel.end, pastedUrl);
      _pending = null;
      _stylesChanged();
      super.value = old.copyWith(
        selection: TextSelection.collapsed(offset: sel.end),
        composing: TextRange.empty,
      );
      return;
    }
    if (newValue.text != old.text) {
      final earlier = _history[newValue.text];
      if (earlier != null) {
        // Back to a text seen before, as after undo: use its styles.
        _styles = earlier.copy();
      } else {
        _followEdit(old.text, newValue.text);
        _unstyleMarkers(newValue.text);
      }
      _pending = null;
      _revision++;
      super.value = newValue;
      _remember();
      return;
    } else if (newValue.selection != old.selection) {
      _pending = null;
    }
    super.value = newValue;
  }

  /// Counts a change to the styles alone (the text stays) and remembers
  /// the new styles for undo.
  void _stylesChanged() {
    _revision++;
    _remember();
  }

  /// Links the text from [start] to [end] to [url] in the styles,
  /// replacing any links there were.
  void _linkStyles(int start, int end, String url) {
    _styles.removeLinks(start, end);
    _styles.apply(InlineStyle.linkTo(url), start, end, true);
  }

  /// The styles that text typed at [offset] gets: those set by [toggle]
  /// at the cursor, or else those around it.
  Set<String> _stylesForTypingAt(int offset) =>
      _pending ?? _styles.stylesForInsertAt(offset);

  /// Moves the styles along with an edit from [before] to [after]: finds
  /// the part that changed and gives any new text the styles around it.
  void _followEdit(String before, String after) {
    final shorter = before.length < after.length ? before.length : after.length;
    var prefix = 0;
    while (prefix < shorter &&
        before.codeUnitAt(prefix) == after.codeUnitAt(prefix)) {
      prefix++;
    }
    var suffix = 0;
    while (suffix < shorter - prefix &&
        before.codeUnitAt(before.length - 1 - suffix) ==
            after.codeUnitAt(after.length - 1 - suffix)) {
      suffix++;
    }
    final removedEnd = before.length - suffix;
    final inserted = after.length - suffix - prefix;
    var styles =
        _pending ??
        (removedEnd > prefix
            // Typing over a selection keeps the style of what it replaces.
            ? _styles.stylesAt(prefix)
            : _styles.stylesForInsertAt(prefix));
    // Text that replaces part of a link stays in it, as when autocorrect
    // fixes a linked word. New text only joins a link when there is link
    // on both sides of it.
    if (removedEnd == prefix) {
      final previous = prefix > 0
          ? _styles.stylesAt(prefix - 1)
          : const <String>{};
      final next = prefix < _styles.length
          ? _styles.stylesAt(prefix)
          : const <String>{};
      bool keep(String s) =>
          !_isLink(s) || (previous.contains(s) && next.contains(s));
      if (!styles.every(keep)) styles = styles.where(keep).toSet();
    }
    _styles.replace(prefix, removedEnd, inserted, styles);
  }

  static bool _isLink(String key) => InlineStyle.urlOf(key) != null;

  /// The address when [next] pastes one web address over selected text
  /// in [old], or null.
  static String? _pastedUrl(TextEditingValue old, TextEditingValue next) {
    final sel = old.selection;
    if (!sel.isValid || sel.isCollapsed) return null;
    final before = old.text;
    final after = next.text;
    final inserted = after.length - (before.length - (sel.end - sel.start));
    if (inserted <= 0) return null;
    if (!after.startsWith(before.substring(0, sel.start)) ||
        !after.endsWith(before.substring(sel.end))) {
      return null;
    }
    final text = after.substring(sel.start, sel.start + inserted).trim();
    if (!_webAddress.hasMatch(text)) return null;
    // Pasting an address over another one replaces it.
    final selected = before.substring(sel.start, sel.end).trim();
    return _webAddress.hasMatch(selected) ? null : text;
  }

  static final _webAddress = RegExp(r'^https?://[^\s]+\.[^\s]+$');

  /// The link the cursor is in or next to, or that covers the whole
  /// selection, with its extent; null when there is none.
  ({String url, int start, int end})? get link {
    final sel = selection;
    if (!sel.isValid || _styles.length == 0) return null;
    final candidates = sel.isCollapsed
        ? [sel.baseOffset - 1, sel.baseOffset]
        : [sel.start];
    for (final i in candidates) {
      if (i < 0 || i >= _styles.length) continue;
      for (final key in _styles.stylesAt(i)) {
        final url = InlineStyle.urlOf(key);
        if (url == null) continue;
        if (!sel.isCollapsed && !_styles.allHave(key, sel.start, sel.end)) {
          continue;
        }
        final extent = _styles.extentOf(key, i);
        return (url: url, start: extent.start, end: extent.end);
      }
    }
    return null;
  }

  /// Links the text from [start] to [end] to [url], replacing any links
  /// there were.
  void setLink(int start, int end, String url) {
    if (start >= end) return;
    _linkStyles(start, end, url);
    _stylesChanged();
    notifyListeners();
  }

  /// Puts [label] in place of the selection, linked to [url], and the
  /// cursor after it.
  void insertLink(String label, String url) {
    final sel = selection.isValid
        ? selection
        : TextSelection.collapsed(offset: text.length);
    value = TextEditingValue(
      text: text.replaceRange(sel.start, sel.end, label),
      selection: TextSelection.collapsed(offset: sel.start + label.length),
    );
    setLink(sel.start, sel.start + label.length, url);
  }

  /// Takes the link off the text at [start] to [end]; the text stays.
  void removeLink(int start, int end) {
    _styles.removeLinks(start, end);
    _stylesChanged();
    notifyListeners();
  }

  /// Whether [style] is on for the selection: every selected character
  /// has it, or, at a cursor, text typed there would get it.
  bool isActive(String style) {
    final sel = selection;
    if (!sel.isValid) return false;
    if (sel.isCollapsed) {
      return _stylesForTypingAt(sel.baseOffset).contains(style);
    }
    return _allHaveOutsideMarkers(style, sel.start, sel.end);
  }

  /// Whether every character from [start] to [end] that is not part of a
  /// bullet has [style]. Bullets are never styled.
  bool _allHaveOutsideMarkers(String style, int start, int end) {
    var any = false;
    for (var j = start; j < end; j++) {
      if (isInMarker(text, j)) continue;
      if (!_styles.stylesAt(j).contains(style)) return false;
      any = true;
    }
    return any;
  }

  /// Turns [style] on for the selected text, or off if all of it has it
  /// already. At a cursor, does the same for the text typed next.
  void toggle(String style) {
    final sel = selection;
    if (!sel.isValid) return;
    if (sel.isCollapsed) {
      final current = _stylesForTypingAt(sel.baseOffset);
      _pending = current.contains(style)
          ? ({...current}..remove(style))
          : {...current, style};
    } else {
      final on = !_allHaveOutsideMarkers(style, sel.start, sel.end);
      _styles.apply(style, sel.start, sel.end, on);
      _unstyleMarkers(text);
      _stylesChanged();
    }
    notifyListeners();
  }

  /// Whether the line with the cursor, or where the selection starts, is a
  /// bullet line.
  bool get isBulletLine {
    final sel = selection;
    if (!sel.isValid) return false;
    return isBulletAt(text, lineStartAt(text, sel.start));
  }

  /// Turns the lines the selection touches into bullets, or back into
  /// plain lines when they all are bullets already. Empty lines in a
  /// selection of several lines are left as they are.
  void toggleBullets() {
    final sel = selection.isValid
        ? selection
        : TextSelection.collapsed(offset: text.length);
    final all = lineStartsBetween(text, sel.start, sel.end);
    // Empty lines between the selected ones never get a bullet, so they
    // don't count when deciding whether to add or remove.
    final starts = all.length == 1
        ? all
        : [
            for (final s in all)
              if (lineEndAt(text, s) != s) s,
          ];
    if (starts.isEmpty) return;
    final remove = starts.every((s) => isBulletAt(text, s));
    var newText = text;
    var base = sel.baseOffset, extent = sel.extentOffset;
    // From the last line up, so earlier positions stay put.
    for (final start in starts.reversed) {
      if (remove) {
        newText = newText.replaceRange(start, start + bulletMarkerLength, '');
        _styles.replace(start, start + bulletMarkerLength, 0, const {});
        base = _afterRemoving(base, start);
        extent = _afterRemoving(extent, start);
      } else {
        if (isBulletAt(newText, start)) continue;
        newText = newText.replaceRange(start, start, bulletMarker);
        _styles.replace(start, start, bulletMarkerLength, const {});
        if (base >= start) base += bulletMarkerLength;
        if (extent >= start) extent += bulletMarkerLength;
      }
    }
    if (newText == text) return;
    _pending = null;
    _revision++;
    super.value = TextEditingValue(
      text: newText,
      selection: TextSelection(baseOffset: base, extentOffset: extent),
    );
    _remember();
  }

  static int _afterRemoving(int offset, int markerStart) =>
      offset <= markerStart
      ? offset
      : offset <= markerStart + bulletMarkerLength
      ? markerStart
      : offset - bulletMarkerLength;

  /// Takes any style off the bullets of [text], so that a bullet never
  /// shows bold or a link.
  void _unstyleMarkers(String text) {
    for (final start in bulletLineStarts(text)) {
      if (_styles.stylesAt(start).isNotEmpty ||
          _styles.stylesAt(start + 1).isNotEmpty) {
        _styles.replace(
          start,
          start + bulletMarkerLength,
          bulletMarkerLength,
          const {},
        );
      }
    }
  }

  /// Changes the edit from [old] to [next] where it touches a bullet, as
  /// described on the class.
  static TextEditingValue _followBulletRules(
    TextEditingValue old,
    TextEditingValue next,
  ) {
    final before = old.text, after = next.text;
    final sel = old.selection;
    if (!sel.isValid) return next;

    TextEditingValue result(String text, int cursor) => TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: cursor),
    );

    // Enter, which may replace a selection.
    if (after == before.replaceRange(sel.start, sel.end, '\n')) {
      final at = sel.start;
      final start = lineStartAt(before, at);
      if (isBulletAt(before, start) && at >= start + bulletMarkerLength) {
        if (sel.isCollapsed &&
            lineEndAt(before, start) == start + bulletMarkerLength) {
          // Enter on an empty bullet ends the list.
          return result(before.replaceRange(start, at, ''), start);
        }
        return result(
          after.replaceRange(at + 1, at + 1, bulletMarker),
          at + 1 + bulletMarkerLength,
        );
      }
      return next;
    }

    if (sel.isCollapsed) {
      final c = sel.baseOffset;
      // Backspace.
      if (c > 0 && after == before.replaceRange(c - 1, c, '')) {
        final start = lineStartAt(before, c);
        if (c == start + bulletMarkerLength && isBulletAt(before, start)) {
          // Just after a bullet: take the bullet away.
          return result(before.replaceRange(start, c, ''), start);
        }
        if (before[c - 1] == '\n' && isBulletAt(before, c)) {
          // Joining a bullet line to the line above takes its bullet away.
          return result(
            before.replaceRange(c - 1, c + bulletMarkerLength, ''),
            c - 1,
          );
        }
        return next;
      }
      // Delete, at the end of the line above a bullet.
      if (c < before.length &&
          before[c] == '\n' &&
          after == before.replaceRange(c, c + 1, '') &&
          isBulletAt(before, c + 1)) {
        return result(
          before.replaceRange(c, c + 1 + bulletMarkerLength, ''),
          c,
        );
      }
      // `- ` or `* ` typed at the start of a line.
      if (c > 0 &&
          after == before.replaceRange(c, c, ' ') &&
          (before[c - 1] == '-' || before[c - 1] == '*') &&
          lineStartAt(before, c - 1) == c - 1) {
        return next.copyWith(
          text: after.replaceRange(c - 1, c + 1, bulletMarker),
          composing: TextRange.empty,
        );
      }
    }

    // Pasted lines that start with `- ` or `* ` become bullets. The marker
    // is as long as those, so nothing moves.
    final pasted = after.length - (before.length - (sel.end - sel.start));
    if (pasted > 1 &&
        after.startsWith(before.substring(0, sel.start)) &&
        after.endsWith(before.substring(sel.end))) {
      var text = after;
      for (final start in lineStartsBetween(
        after,
        sel.start,
        sel.start + pasted,
      )) {
        if (start < sel.start) continue;
        if (text.startsWith('- ', start) || text.startsWith('* ', start)) {
          text = text.replaceRange(start, start + 2, bulletMarker);
        }
      }
      if (text != after) return next.copyWith(text: text);
    }
    return next;
  }

  /// Moves a cursor that would stop inside or just before a bullet to just
  /// after it, or, when it steps left from there, to the end of the line
  /// above.
  static TextEditingValue _keepCursorOutOfMarker(
    TextEditingValue old,
    TextEditingValue next,
  ) {
    final sel = next.selection;
    if (!sel.isValid || !sel.isCollapsed) return next;
    final text = next.text;
    final start = lineStartAt(text, sel.baseOffset);
    if (!isBulletAt(text, start) ||
        sel.baseOffset >= start + bulletMarkerLength) {
      return next;
    }
    // One step left from just after the bullet, as with the arrow key.
    final movingLeft =
        sel.baseOffset == start + 1 &&
        old.selection.isCollapsed &&
        old.selection.baseOffset == start + bulletMarkerLength;
    final offset = movingLeft && start > 0
        ? start - 1
        : start + bulletMarkerLength;
    return next.copyWith(selection: TextSelection.collapsed(offset: offset));
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final composing = value.composing;
    final showComposing = withComposing && value.isComposingRangeValid;
    final cuts = <int>{0, text.length};
    for (final run in _styles.runs) {
      cuts.add(run.start);
    }
    for (final start in bulletLineStarts(text)) {
      cuts.addAll([start, start + bulletMarkerLength]);
    }
    if (showComposing) cuts.addAll([composing.start, composing.end]);
    final sorted = cuts.toList()..sort();
    return TextSpan(
      style: style,
      children: [
        for (var i = 0; i + 1 < sorted.length; i++)
          _span(
            context,
            sorted[i],
            sorted[i + 1],
            showComposing &&
                sorted[i] >= composing.start &&
                sorted[i + 1] <= composing.end,
          ),
      ],
    );
  }

  TextSpan _span(BuildContext context, int start, int end, bool composing) {
    final styles = _styles.stylesAt(start);
    final linked = styles.any(_isLink);
    if (isInMarker(text, start)) {
      // Muted, so the words stand out more than the bullets.
      return TextSpan(
        text: text.substring(start, end),
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          decoration: composing ? TextDecoration.underline : null,
        ),
      );
    }
    return TextSpan(
      text: text.substring(start, end),
      style: TextStyle(
        fontWeight: styles.contains(InlineStyle.bold) ? FontWeight.bold : null,
        fontStyle: styles.contains(InlineStyle.italic)
            ? FontStyle.italic
            : null,
        color: linked ? Theme.of(context).colorScheme.primary : null,
        decoration: composing || linked ? TextDecoration.underline : null,
      ),
    );
  }
}
