// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:math';

import 'bullets.dart';
import 'inline_styles.dart';

final Random _random = Random();

/// Creates a short id that is unique within the running app.
///
/// Block ids only live in memory, so that widgets keep their state while
/// blocks are reordered. They are not written to the note file.
String newBlockId() =>
    '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
    '${_random.nextInt(0x3fffffff).toRadixString(36)}';

/// [value] if it is a string, or else an empty one. Note files are read
/// field by field like this, so a field of the wrong type is ignored
/// instead of making the whole note unreadable.
String stringField(Object? value) => value is String ? value : '';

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
  static Block fromJson(Map<String, dynamic> json) =>
      switch (json['type']) {
        TextBlock.typeName => TextBlock.fromJson(json),
        ChecklistBlock.typeName => ChecklistBlock.fromJson(json),
        ImageBlock.typeName => ImageBlock.fromJson(json),
        TableBlock.typeName => TableBlock.fromJson(json),
        _ => null,
      } ??
      UnknownBlock(Map<String, dynamic>.of(json));

  /// Whether the block holds nothing worth keeping, so that a new note
  /// made only of such blocks is not saved.
  bool get isEmpty;

  /// The block's text, line by line, for the notes list.
  Iterable<String> get previewLines;
}

/// The fields of [json] that are not in [known].
Map<String, dynamic> _extra(Map<String, dynamic> json, Set<String> known) => {
  for (final e in json.entries)
    if (!known.contains(e.key)) e.key: e.value,
};

/// A block of text, which can be partly bold or italic and have bullet
/// lines (see `bullets.dart`). It is edited with Flutter's standard text
/// field.
class TextBlock extends Block {
  TextBlock({
    super.id,
    this.text = '',
    List<StyleRange>? styles,
    Map<String, dynamic>? extra,
  }) : styles = styles ?? <StyleRange>[],
       extra = extra ?? <String, dynamic>{};

  static TextBlock fromJson(Map<String, dynamic> json) {
    final text = stringField(json['text']);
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
  }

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

  @override
  bool get isEmpty => text.trim().isEmpty;

  @override
  Iterable<String> get previewLines => text.split('\n').map(withoutBullet);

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
    text: stringField(json['text']),
    checked: json['checked'] == true,
    extra: _extra(json, const {'text', 'checked'}),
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

  static ChecklistBlock fromJson(Map<String, dynamic> json) {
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
  }

  static const typeName = 'checklist';

  final List<ChecklistItem> items;
  final Map<String, dynamic> extra;

  @override
  String get type => typeName;

  @override
  bool get isEmpty => items.every((i) => i.text.trim().isEmpty);

  @override
  Iterable<String> get previewLines => items.map((i) => i.text);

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

/// One picture of an image block.
///
/// The picture itself is not inside the note file. [file] names it in the
/// note store, for example `images/20261221-183005-mf2k3a.jpg` next to the
/// notes.
class ImageItem {
  ImageItem({
    required this.file,
    this.width,
    this.height,
    Map<String, dynamic>? extra,
  }) : extra = extra ?? <String, dynamic>{};

  factory ImageItem.fromJson(Map<String, dynamic> json) => ImageItem(
    file: json['file'] as String,
    width: _size(json['width']),
    height: _size(json['height']),
    extra: _extra(json, const {
      'file',
      'width',
      'height',
      // Block fields, when read from the early single-picture form.
      'type',
      'caption',
    }),
  );

  static int? _size(Object? value) => value is num ? value.toInt() : null;

  final String file;

  /// The picture's size in pixels, when known, so its space can be kept
  /// while it loads.
  final int? width;
  final int? height;

  final Map<String, dynamic> extra;

  double? get aspectRatio => (width != null && height != null && height! > 0)
      ? width! / height!
      : null;

  Map<String, dynamic> toJson() => {
    ...extra,
    'file': file,
    'width': ?width,
    'height': ?height,
  };
}

/// One or more pictures with an optional caption.
///
/// An image block always has at least one picture.
class ImageBlock extends Block {
  ImageBlock({
    super.id,
    required List<ImageItem> images,
    this.caption = '',
    Map<String, dynamic>? extra,
  }) : assert(images.isNotEmpty),
       images = List.of(images),
       extra = extra ?? <String, dynamic>{};

  /// Reads an image block, or returns null when it has no picture: there
  /// is nothing to show then, and it is kept as an [UnknownBlock] so that
  /// saving does not change it.
  static ImageBlock? fromJson(Map<String, dynamic> json) {
    final rawImages = json['images'];
    final images = <ImageItem>[
      if (rawImages is List)
        for (final item in rawImages)
          if (item is Map && item['file'] is String)
            ImageItem.fromJson(Map<String, dynamic>.from(item)),
    ];
    // Early builds wrote one picture straight into the block.
    final single = json['file'];
    if (rawImages == null && single is String && single.isNotEmpty) {
      images.add(ImageItem.fromJson(json));
    }
    if (images.isEmpty) return null;
    return ImageBlock(
      images: images,
      caption: stringField(json['caption']),
      extra: _extra(json, const {
        'type',
        'images',
        'caption',
        'file',
        'width',
        'height',
      }),
    );
  }

  static const typeName = 'image';

  final List<ImageItem> images;
  String caption;

  final Map<String, dynamic> extra;

  @override
  String get type => typeName;

  /// A picture is always worth keeping.
  @override
  bool get isEmpty => false;

  @override
  Iterable<String> get previewLines => [if (caption.trim().isNotEmpty) caption];

  /// Removes picture [index] unless it is the only one. Returns whether it
  /// did.
  bool removeImage(int index) {
    if (images.length <= 1) return false;
    images.removeAt(index);
    return true;
  }

  @override
  Map<String, dynamic> toJson() => {
    ...extra,
    'type': type,
    'images': [for (final i in images) i.toJson()],
    if (caption.isNotEmpty) 'caption': caption,
  };
}

/// A grid of plain text cells. The first row can be a header.
///
/// The grid is always rectangular, with at least one row and one column:
/// short rows from a file are filled up with empty cells.
class TableBlock extends Block {
  TableBlock({
    super.id,
    List<List<String>>? rows,
    this.header = false,
    Map<String, dynamic>? extra,
  }) : rows = _rectangular(rows),
       extra = extra ?? <String, dynamic>{};

  /// An empty table with a header row and two more rows of [columns] cells.
  factory TableBlock.empty({int columns = 3}) => TableBlock(
    rows: [for (var r = 0; r < 3; r++) List.filled(columns, '')],
    header: true,
  );

  /// Reads a table, or returns null when it has no cell: it is kept as an
  /// [UnknownBlock] then, so that saving does not change it.
  static TableBlock? fromJson(Map<String, dynamic> json) {
    final rawRows = json['rows'];
    final rows = <List<String>>[
      if (rawRows is List)
        for (final row in rawRows)
          if (row is List) [for (final cell in row) _cellText(cell)],
    ];
    if (rows.every((r) => r.isEmpty)) return null;
    return TableBlock(
      rows: rows,
      header: json['header'] == true,
      extra: _extra(json, const {'type', 'rows', 'header'}),
    );
  }

  static String _cellText(Object? cell) => switch (cell) {
    null => '',
    final String s => s,
    _ => '$cell',
  };

  static const typeName = 'table';

  final List<List<String>> rows;

  /// Whether the first row is a header.
  bool header;

  final Map<String, dynamic> extra;

  int get rowCount => rows.length;
  int get columnCount => rows.first.length;

  @override
  String get type => typeName;

  @override
  bool get isEmpty => rows.every((r) => r.every((c) => c.trim().isEmpty));

  /// One line per row that has text, its cells joined by a dot.
  @override
  Iterable<String> get previewLines sync* {
    for (final row in rows) {
      final text = row.where((c) => c.trim().isNotEmpty).join(' · ');
      if (text.isNotEmpty) yield text;
    }
  }

  static List<List<String>> _rectangular(List<List<String>>? source) {
    final rows = [for (final r in source ?? const <List<String>>[]) List.of(r)];
    if (rows.isEmpty) rows.add(['']);
    var width = 1;
    for (final r in rows) {
      if (r.length > width) width = r.length;
    }
    for (final r in rows) {
      while (r.length < width) {
        r.add('');
      }
    }
    return rows;
  }

  /// Inserts an empty row at [index].
  void insertRow(int index) => rows.insert(
    index.clamp(0, rowCount),
    List.filled(columnCount, '', growable: true),
  );

  /// Inserts an empty column at [index].
  void insertColumn(int index) {
    final at = index.clamp(0, columnCount);
    for (final r in rows) {
      r.insert(at, '');
    }
  }

  /// Removes row [index] unless it is the only one. Returns the removed
  /// cells, or null.
  List<String>? removeRow(int index) =>
      rowCount <= 1 ? null : rows.removeAt(index);

  /// Removes column [index] unless it is the only one. Returns the removed
  /// cells, top to bottom, or null.
  List<String>? removeColumn(int index) {
    if (columnCount <= 1) return null;
    return [for (final r in rows) r.removeAt(index)];
  }

  /// Moves row [from] to [to], shifting the rows between.
  void moveRow(int from, int to) => rows.insert(to, rows.removeAt(from));

  /// Moves column [from] to [to], shifting the columns between.
  void moveColumn(int from, int to) {
    for (final r in rows) {
      r.insert(to, r.removeAt(from));
    }
  }

  @override
  Map<String, dynamic> toJson() => {
    ...extra,
    'type': type,
    if (header) 'header': true,
    'rows': [for (final r in rows) List.of(r)],
  };
}

/// A block of a type this version of Kancil cannot show or edit.
class UnknownBlock extends Block {
  UnknownBlock(this.json, {super.id});

  final Map<String, dynamic> json;

  @override
  String get type => json['type']?.toString() ?? 'unknown';

  /// Kept because this version cannot tell whether it matters.
  @override
  bool get isEmpty => false;

  @override
  Iterable<String> get previewLines => const [];

  @override
  Map<String, dynamic> toJson() => Map<String, dynamic>.of(json);
}
