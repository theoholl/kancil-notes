import 'block.dart';

/// A note: a title and an ordered list of blocks, saved as one JSON file.
class Note {
  Note({
    required this.id,
    this.title = '',
    List<Block>? blocks,
    DateTime? created,
    DateTime? updated,
  }) : blocks = blocks ?? <Block>[],
       created = created ?? DateTime.now(),
       updated = updated ?? created ?? DateTime.now();

  /// Creates an empty note with a fresh id and one empty text block.
  factory Note.empty() => Note(id: newNoteId(), blocks: [TextBlock()]);

  /// Version of the file format. Raise it when a change would make older
  /// versions of Kancil misread a file.
  static const formatVersion = 1;

  /// The file name without `.json`. Not stored inside the file.
  final String id;
  String title;
  final List<Block> blocks;
  final DateTime created;
  DateTime updated;

  /// True when the note has no title and no text worth keeping.
  bool get isBlank =>
      title.trim().isEmpty && blocks.every((b) => b is TextBlock && b.isEmpty);

  /// The title, or else the first line of text, for the notes list.
  String get displayTitle {
    if (title.trim().isNotEmpty) return title.trim();
    for (final b in blocks) {
      if (b is TextBlock && !b.isEmpty) {
        return b.text.trim().split('\n').first;
      }
    }
    return 'Untitled';
  }

  /// A short preview of the text, for the notes list.
  String get preview {
    final text = blocks
        .whereType<TextBlock>()
        .map((b) => b.text.trim())
        .where((t) => t.isNotEmpty)
        .join(' ')
        .replaceAll(RegExp(r'\s+'), ' ');
    if (title.trim().isEmpty) {
      // The first line is already the title; skip it.
      final first = displayTitle;
      if (text.startsWith(first)) return text.substring(first.length).trim();
    }
    return text;
  }

  /// Inserts an empty text block at [index] (the end by default).
  TextBlock insertTextBlock([int? index]) {
    final block = TextBlock();
    blocks.insert(index ?? blocks.length, block);
    return block;
  }

  /// Removes the block with [id]. Returns its old position, or -1.
  int removeBlock(String id) {
    final index = blocks.indexWhere((b) => b.id == id);
    if (index >= 0) blocks.removeAt(index);
    return index;
  }

  /// Moves the block at [from] so that it ends up at position [to].
  void moveBlock(int from, int to) {
    if (from == to) return;
    final block = blocks.removeAt(from);
    blocks.insert(to.clamp(0, blocks.length), block);
  }

  Map<String, dynamic> toJson() => {
    'version': formatVersion,
    'title': title,
    'created': created.toUtc().toIso8601String(),
    'updated': updated.toUtc().toIso8601String(),
    'blocks': [for (final b in blocks) b.toJson()],
  };

  factory Note.fromJson(String id, Map<String, dynamic> json) {
    final rawBlocks = json['blocks'];
    return Note(
      id: id,
      title: json['title'] as String? ?? '',
      created: DateTime.tryParse(json['created'] as String? ?? '')?.toLocal(),
      updated: DateTime.tryParse(json['updated'] as String? ?? '')?.toLocal(),
      blocks: [
        if (rawBlocks is List)
          for (final b in rawBlocks)
            if (b is Map) Block.fromJson(Map<String, dynamic>.from(b)),
      ],
    );
  }
}

/// A file-name-safe id that sorts by creation time.
String newNoteId() {
  final now = DateTime.now().toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  final stamp =
      '${now.year}${two(now.month)}${two(now.day)}-'
      '${two(now.hour)}${two(now.minute)}${two(now.second)}';
  final id = newBlockId();
  return '$stamp-${id.substring(id.length - 6)}';
}
