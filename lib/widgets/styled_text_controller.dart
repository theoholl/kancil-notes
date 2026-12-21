import 'package:material_ui/material_ui.dart';

import '../models/inline_styles.dart';

/// A text controller that also knows which parts of the text are bold or
/// italic, keeps that in step as the text is edited, and shows it.
///
/// Typed text takes on the styles of the character before it. After
/// [toggle] with no text selected, the next typed text uses the toggled
/// styles instead, until the cursor moves.
class StyledTextController extends TextEditingController {
  StyledTextController({String text = '', List<StyleRange> styles = const []})
    : _styles = StyleMap.fromRanges(text.length, styles),
      super(text: text);

  final StyleMap _styles;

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
    if (newValue.text != old.text) {
      _followEdit(old.text, newValue.text);
      _pending = null;
      _revision++;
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
    final styles =
        _pending ??
        (removedEnd > prefix
            // Typing over a selection keeps the style of what it replaces.
            ? _styles.stylesAt(prefix)
            : _styles.stylesForInsertAt(prefix));
    _styles.replace(prefix, removedEnd, inserted, styles);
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
            sorted[i],
            sorted[i + 1],
            showComposing &&
                sorted[i] >= composing.start &&
                sorted[i + 1] <= composing.end,
          ),
      ],
    );
  }

  TextSpan _span(int start, int end, bool composing) {
    final styles = _styles.stylesAt(start);
    return TextSpan(
      text: text.substring(start, end),
      style: TextStyle(
        fontWeight: styles.contains(InlineStyle.bold) ? FontWeight.bold : null,
        fontStyle: styles.contains(InlineStyle.italic)
            ? FontStyle.italic
            : null,
        decoration: composing ? TextDecoration.underline : null,
      ),
    );
  }
}
