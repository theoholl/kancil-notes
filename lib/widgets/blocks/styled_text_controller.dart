// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

import 'package:material_ui/material_ui.dart';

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
  set value(TextEditingValue newValue) {
    final old = super.value;
    final pastedUrl = _pastedUrl(old, newValue);
    if (pastedUrl != null) {
      final sel = old.selection;
      _styles.removeLinks(sel.start, sel.end);
      _styles.apply(InlineStyle.linkTo(pastedUrl), sel.start, sel.end, true);
      _pending = null;
      _revision++;
      _remember();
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
    _styles.removeLinks(start, end);
    _styles.apply(InlineStyle.linkTo(url), start, end, true);
    _revision++;
    _remember();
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
    _revision++;
    _remember();
    notifyListeners();
  }

  /// Whether [style] is on for the selection: every selected character
  /// has it, or, at a cursor, text typed there would get it.
  bool isActive(String style) {
    final sel = selection;
    if (!sel.isValid) return false;
    if (sel.isCollapsed) {
      return (_pending ?? _styles.stylesForInsertAt(sel.baseOffset)).contains(
        style,
      );
    }
    return _styles.allHave(style, sel.start, sel.end);
  }

  /// Turns [style] on for the selected text, or off if all of it has it
  /// already. At a cursor, does the same for the text typed next.
  void toggle(String style) {
    final sel = selection;
    if (!sel.isValid) return;
    if (sel.isCollapsed) {
      final current = _pending ?? _styles.stylesForInsertAt(sel.baseOffset);
      _pending = current.contains(style)
          ? ({...current}..remove(style))
          : {...current, style};
    } else {
      final on = !_styles.allHave(style, sel.start, sel.end);
      _styles.apply(style, sel.start, sel.end, on);
      _revision++;
      _remember();
    }
    notifyListeners();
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
