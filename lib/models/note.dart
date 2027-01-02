// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'block.dart';
import 'note_preview.dart';

/// A note: a title and an ordered list of blocks, saved as one JSON file.
class Note {
  Note({
    required this.id,
    this.title = '',
    List<Block>? blocks,
    DateTime? created,
    DateTime? updated,
    this.fileVersion = formatVersion,
    this.pinned,
    Map<String, dynamic>? extra,
  }) : extra = extra ?? <String, dynamic>{},
       blocks = blocks ?? <Block>[],
       created = created ?? DateTime.now(),
       updated = updated ?? created ?? DateTime.now();

  /// Creates an empty note with a fresh id and one empty text block.
  factory Note.empty() => Note(id: newNoteId(), blocks: [TextBlock()]);

  /// Creates the quick to-do list shown on the home screen: a note titled
  /// "To do" with one checklist, pinned as [todoPin].
  factory Note.quickTodo() => Note(
    id: newNoteId(),
    title: 'To do',
    blocks: [ChecklistBlock()],
    pinned: todoPin,
  );

  /// The [pinned] value of the quick to-do list.
  static const todoPin = 'todo';

  /// Version of the file format. Raise it when a change would make older
  /// versions of Kancil misread a file.
  static const formatVersion = 1;

  /// The file name without `.json`. Not stored inside the file.
  final String id;
  String title;
  final List<Block> blocks;
  final DateTime created;
  DateTime updated;

  /// Where the note is pinned, or null for an ordinary note: [todoPin]
  /// for the quick to-do list on the home screen, [topPin] for a note
  /// pinned to the top of the notes list. Older versions of Kancil keep
  /// the field and show the note as any other.
  String? pinned;

  /// The [pinned] value of a note pinned to the top of the notes list.
  static const topPin = 'top';

  /// Whether this is the quick to-do list on the home screen.
  bool get isQuickTodo => pinned == todoPin;

  /// Whether the note is pinned to the top of the notes list.
  bool get isPinnedToTop => pinned == topPin;

  /// The format version the note's file was written with.
  final int fileVersion;

  /// Whether the file comes from a newer Kancil whose format this version
  /// may misread. Such a note is shown, but changes to it are not saved.
  bool get isFromNewerVersion => fileVersion > formatVersion;

  /// Top-level fields this version does not understand. They are written
  /// back unchanged.
  final Map<String, dynamic> extra;

  /// True when the note has no title and no text worth keeping.
  bool get isBlank => title.trim().isEmpty && blocks.every((b) => b.isEmpty);

  /// The first line of text that isn't blank, for titles and previews:
  /// its block, its place among that block's preview lines, and its text,
  /// trimmed. Null when every line is blank.
  ({int block, int line, String text})? get _firstLine {
    for (var b = 0; b < blocks.length; b++) {
      var l = 0;
      for (final line in blocks[b].previewLines) {
        final text = line.trim();
        if (text.isNotEmpty) return (block: b, line: l, text: text);
        l++;
      }
    }
    return null;
  }

  /// The title, or else the first line of text. Empty when the note has
  /// neither, such as a note with only pictures.
  String get textTitle {
    if (title.trim().isNotEmpty) return title.trim();
    return _firstLine?.text ?? '';
  }

  /// The title, or else the first line of text, for the notes list. A
  /// note with neither shows "Untitled".
  String get displayTitle {
    final text = textTitle;
    return text.isEmpty ? 'Untitled' : text;
  }

  /// What the notes list shows under the title: one line per block with
  /// text. Without a title, the line shown as the title is left out.
  List<PreviewLine> get richPreview {
    final skip = title.trim().isEmpty ? _firstLine : null;
    final skipBlock = skip?.block ?? -1, skipLine = skip?.line ?? -1;
    final lines = <PreviewLine>[];
    for (var b = 0; b < blocks.length; b++) {
      final line = previewOf(blocks[b], skip: b == skipBlock ? skipLine : -1);
      if (line == null) continue;
      // Text blocks one after another run on, like paragraphs; checklists
      // and tables start a line of their own.
      if (lines.lastOrNull case final last? when last.isProse && line.isProse) {
        lines.last = last.followedBy(line);
      } else {
        lines.add(line);
      }
    }
    return lines;
  }

  /// [richPreview] as text, one line per block.
  String get preview => richPreview.map((l) => l.plain).join('\n');

  /// Inserts [block] at [index] (the end by default) and returns it.
  T insertBlock<T extends Block>(T block, [int? index]) {
    blocks.insert((index ?? blocks.length).clamp(0, blocks.length), block);
    return block;
  }

  /// The picture files that the note's image blocks point to.
  Iterable<String> get imageFiles =>
      blocks.whereType<ImageBlock>().expand((b) => b.images.map((i) => i.file));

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
    ...extra,
    'version': formatVersion,
    'title': title,
    'created': created.toUtc().toIso8601String(),
    'updated': updated.toUtc().toIso8601String(),
    'blocks': [for (final b in blocks) b.toJson()],
    'pinned': ?pinned,
  };

  static const _knownFields = {
    'version',
    'title',
    'created',
    'updated',
    'blocks',
    'pinned',
  };

  factory Note.fromJson(String id, Map<String, dynamic> json) {
    final rawBlocks = json['blocks'];
    final version = json['version'];
    DateTime? date(Object? value) =>
        value is String ? DateTime.tryParse(value)?.toLocal() : null;
    return Note(
      id: id,
      title: stringField(json['title']),
      created: date(json['created']),
      updated: date(json['updated']),
      fileVersion: version is int ? version : formatVersion,
      pinned: json['pinned'] is String ? json['pinned'] as String : null,
      extra: {
        for (final e in json.entries)
          if (!_knownFields.contains(e.key)) e.key: e.value,
      },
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
