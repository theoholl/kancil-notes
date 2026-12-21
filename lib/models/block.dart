import 'dart:math';

import 'inline_styles.dart';

final Random _random = Random();

/// Creates a short id that is unique within the running app.
///
/// Block ids only live in memory, so that widgets keep their state while
/// blocks are reordered. They are not written to the note file.
String newBlockId() =>
    '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
    '${_random.nextInt(0x3fffffff).toRadixString(36)}';

/// One block of a note. A note is an ordered list of blocks.
sealed class Block {
  Block({String? id}) : id = id ?? newBlockId();

  /// In-memory identity, not saved to disk.
  final String id;

  /// The `type` field written to the note file.
  String get type;

  Map<String, dynamic> toJson();

  /// Reads a block from its JSON form.
  ///
  /// Block types this version does not know (for example a table written by
  /// a newer Kancil) are kept as [UnknownBlock] so that saving the note does
  /// not lose them.
  static Block fromJson(Map<String, dynamic> json) {
    switch (json['type']) {
      case TextBlock.typeName:
        final text = json['text'] as String? ?? '';
        final rawStyles = json['styles'];
        return TextBlock(
          text: text,
          // Read through a StyleMap, which drops parts outside the text and
          // merges overlapping ranges.
          styles: StyleMap.fromRanges(text.length, [
            if (rawStyles is List)
              for (final r in rawStyles) ?StyleRange.fromJson(r),
          ]).toRanges(),
          extra: _extra(json, const {'type', 'text', 'styles'}),
        );
      case ChecklistBlock.typeName:
        final rawItems = json['items'];
        return ChecklistBlock(
          items: [
            if (rawItems is List)
              for (final item in rawItems)
                if (item is Map)
                  ChecklistItem.fromJson(Map<String, dynamic>.from(item)),
          ],
          extra: _extra(json, const {'type', 'items'}),
        );
      default:
        return UnknownBlock(Map<String, dynamic>.of(json));
    }
  }

  static Map<String, dynamic> _extra(
    Map<String, dynamic> json,
    Set<String> known,
  ) => {
    for (final e in json.entries)
      if (!known.contains(e.key)) e.key: e.value,
  };
}

/// A block of text, which can be partly bold or italic. It is edited with
/// Flutter's standard text field.
class TextBlock extends Block {
  TextBlock({
    super.id,
    this.text = '',
    List<StyleRange>? styles,
    Map<String, dynamic>? extra,
  }) : styles = styles ?? <StyleRange>[],
       extra = extra ?? <String, dynamic>{};

  static const typeName = 'text';

  String text;

  /// Bold, italic and other inline styles over [text]. See
  /// `inline_styles.dart` for how they are written to the file.
  List<StyleRange> styles;

  /// Fields this version does not understand yet. They are written back
  /// unchanged.
  final Map<String, dynamic> extra;

  @override
  String get type => typeName;

  bool get isEmpty => text.trim().isEmpty;

  @override
  Map<String, dynamic> toJson() => {
    ...extra,
    'type': type,
    'text': text,
    if (styles.isNotEmpty) 'styles': [for (final r in styles) r.toJson()],
  };
}

/// One line of a checklist: a checkbox and its own text.
class ChecklistItem {
  ChecklistItem({
    String? id,
    this.text = '',
    this.checked = false,
    Map<String, dynamic>? extra,
  }) : id = id ?? newBlockId(),
       extra = extra ?? <String, dynamic>{};

  factory ChecklistItem.fromJson(Map<String, dynamic> json) => ChecklistItem(
    text: json['text'] as String? ?? '',
    checked: json['checked'] == true,
    extra: Block._extra(json, const {'text', 'checked'}),
  );

  /// In-memory identity, not saved to disk.
  final String id;
  String text;
  bool checked;
  final Map<String, dynamic> extra;

  Map<String, dynamic> toJson() => {...extra, 'text': text, 'checked': checked};
}

/// A list of items, each with a checkbox and its own text.
///
/// A checklist always has at least one item, so there is somewhere to type.
class ChecklistBlock extends Block {
  ChecklistBlock({
    super.id,
    List<ChecklistItem>? items,
    Map<String, dynamic>? extra,
  }) : items = (items == null || items.isEmpty) ? [ChecklistItem()] : items,
       extra = extra ?? <String, dynamic>{};

  static const typeName = 'checklist';

  final List<ChecklistItem> items;
  final Map<String, dynamic> extra;

  @override
  String get type => typeName;

  bool get isEmpty => items.every((i) => i.text.trim().isEmpty);

  /// Splits item [index] at [offset]: the text after it moves to a new item
  /// below, which is returned. Used when Enter is pressed.
  ChecklistItem splitItem(int index, int offset) {
    final item = items[index];
    final at = offset.clamp(0, item.text.length);
    final next = ChecklistItem(text: item.text.substring(at));
    item.text = item.text.substring(0, at);
    items.insert(index + 1, next);
    return next;
  }

  /// Moves the item at [from] so that it ends up at position [to].
  void moveItem(int from, int to) {
    if (from == to) return;
    final item = items.removeAt(from);
    items.insert(to.clamp(0, items.length), item);
  }

  /// Removes item [index] unless it is the only one. Returns whether it did.
  bool removeItem(int index) {
    if (items.length <= 1) return false;
    items.removeAt(index);
    return true;
  }

  @override
  Map<String, dynamic> toJson() => {
    ...extra,
    'type': type,
    'items': [for (final i in items) i.toJson()],
  };
}

/// A block of a type this version of Kancil cannot show or edit.
class UnknownBlock extends Block {
  UnknownBlock(this.json, {super.id});

  final Map<String, dynamic> json;

  @override
  String get type => json['type']?.toString() ?? 'unknown';

  @override
  Map<String, dynamic> toJson() => Map<String, dynamic>.of(json);
}
