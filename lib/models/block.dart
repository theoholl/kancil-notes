import 'dart:math';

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
        return TextBlock(
          text: json['text'] as String? ?? '',
          extra: _extra(json, const {'type', 'text'}),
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

/// A block of plain text, edited with Flutter's standard text field.
class TextBlock extends Block {
  TextBlock({super.id, this.text = '', Map<String, dynamic>? extra})
    : extra = extra ?? <String, dynamic>{};

  static const typeName = 'text';

  String text;

  /// Fields this version does not understand yet (such as style ranges
  /// written by a newer version). They are written back unchanged.
  final Map<String, dynamic> extra;

  @override
  String get type => typeName;

  bool get isEmpty => text.trim().isEmpty;

  @override
  Map<String, dynamic> toJson() => {...extra, 'type': type, 'text': text};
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
