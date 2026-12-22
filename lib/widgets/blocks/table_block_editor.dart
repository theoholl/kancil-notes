// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../models/block.dart';
import 'note_editing_scope.dart';
import '../undo_bar.dart';

/// What the note's table bar can do to the table being edited. The table
/// editor provides it while one of its cells has focus.
class TableEditing extends ChangeNotifier {
  TableEditing._(this._state);

  final _TableBlockEditorState _state;

  TableBlock get table => _state.widget.block;

  /// The cell that has focus, as row and column.
  int get row => _state._focusedRow;
  int get column => _state._focusedColumn;

  bool get header => table.header;
  bool get canDeleteRow => table.rowCount > 1;
  bool get canDeleteColumn => table.columnCount > 1;

  void addRowBelow() => _state._insertRow(row + 1);
  void addColumnRight() => _state._insertColumn(column + 1);
  void deleteRow() => _state._deleteRow(row);
  void deleteColumn() => _state._deleteColumn(column);
  void toggleHeader() => _state._toggleHeader();

  void _changed() => notifyListeners();
}

/// Edits a table block in place: each cell is its own standard text field.
///
/// The keyboard's Next key moves to the next cell, row by row; on the last
/// cell it adds a row. Columns are as wide as their longest text, between
/// [minColumnWidth] and [maxColumnWidth]; longer text wraps. A table
/// narrower than the note is widened to fill it. A table wider
/// than the note scrolls sideways, with a fade at the edge that has more.
class TableBlockEditor extends StatefulWidget {
  const TableBlockEditor({
    super.key,
    required this.block,
    required this.onChanged,
    this.autofocus = false,
  });

  final TableBlock block;
  final VoidCallback onChanged;
  final bool autofocus;

  static const minColumnWidth = 80.0;
  static const maxColumnWidth = 200.0;

  /// Space between the table's border and the edge of the block.
  static const margin = 8.0;

  /// Space around a cell's text.
  // 12 above and below make a one-line cell 48 high, big enough to tap.
  static const cellPadding = EdgeInsets.symmetric(horizontal: 10, vertical: 12);

  @override
  State<TableBlockEditor> createState() => _TableBlockEditorState();
}

class _TableBlockEditorState extends State<TableBlockEditor> {
  late final TableEditing _editing = TableEditing._(this);

  /// Stable ids for rows and columns, so a cell keeps its text field (and
  /// focus) when rows or columns are added or removed around it.
  late final List<int> _rowIds = [for (var i = 0; i < _table.rowCount; i++) i];
  late final List<int> _columnIds = [
    for (var i = 0; i < _table.columnCount; i++) i,
  ];
  late int _nextId = math.max(_table.rowCount, _table.columnCount);

  final Map<(int, int), TextEditingController> _controllers = {};
  final Map<(int, int), FocusNode> _focusNodes = {};

  final ScrollController _scroll = ScrollController();

  int _focusedRow = 0;
  int _focusedColumn = 0;

  TableBlock get _table => widget.block;

  /// Holds the table being edited, for the note's table bar. Set while one
  /// of this table's cells has focus. Kept here because [dispose] cannot
  /// look it up.
  ValueNotifier<TableEditing?>? _target;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The theme or the text size may have changed.
    _widths = null;
    _target = NoteEditingScope.maybeOf(context)?.tableTarget;
  }

  /// Each column's width, measured once and kept until its text, the
  /// table's shape or the text style changes. Null when all are stale.
  List<double>? _widths;

  /// Columns whose text changed since [_widths] was measured.
  final Set<int> _staleColumns = {};

  @override
  void initState() {
    super.initState();
    if (widget.autofocus) _focusCell(0, 0);
  }

  @override
  void didUpdateWidget(TableBlockEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    _widths = null;
  }

  @override
  void dispose() {
    final target = _target;
    if (target != null && target.value == _editing) target.value = null;
    for (final c in _controllers.values) {
      c.dispose();
    }
    for (final f in _focusNodes.values) {
      f.dispose();
    }
    _scroll.dispose();
    _editing.dispose();
    super.dispose();
  }

  (int, int) _key(int row, int column) => (_rowIds[row], _columnIds[column]);

  TextEditingController _controller(int row, int column) =>
      _controllers.putIfAbsent(
        _key(row, column),
        () => TextEditingController(text: _table.rows[row][column]),
      );

  FocusNode _focusNode(int row, int column) {
    final key = _key(row, column);
    return _focusNodes.putIfAbsent(key, () {
      final node = FocusNode(debugLabel: 'table cell');
      node.addListener(() => _cellFocusChanged(key, node));
      return node;
    });
  }

  void _cellFocusChanged((int, int) key, FocusNode node) {
    final target = _target;
    if (node.hasFocus) {
      final row = _rowIds.indexOf(key.$1);
      final column = _columnIds.indexOf(key.$2);
      if (row < 0 || column < 0) return;
      _focusedRow = row;
      _focusedColumn = column;
      target?.value = _editing;
      _editing._changed();
    } else if (target != null &&
        target.value == _editing &&
        !_focusNodes.values.any((n) => n.hasFocus)) {
      // Another cell of this table may be taking focus right after; only
      // let go once none has it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (!_focusNodes.values.any((n) => n.hasFocus) &&
            target.value == _editing) {
          target.value = null;
        }
      });
    }
  }

  void _focusCell(int row, int column) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final controller = _controller(row, column);
      controller.selection = TextSelection.collapsed(
        offset: controller.text.length,
      );
      _focusNode(row, column).requestFocus();
    });
  }

  void _forgetCell((int, int) key) {
    _controllers.remove(key)?.dispose();
    final node = _focusNodes.remove(key);
    // The field may still hold the node until the next frame.
    if (node != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => node.dispose());
    }
  }

  /// Records a change to the table's shape or header.
  void _changed() {
    _widths = null;
    widget.onChanged();
    _editing._changed();
  }

  /// Moves to the next cell; from the last cell, adds a row first.
  void _next(int row, int column) {
    if (column + 1 < _table.columnCount) {
      _focusCell(row, column + 1);
    } else if (row + 1 < _table.rowCount) {
      _focusCell(row + 1, 0);
    } else {
      _insertRow(row + 1);
    }
  }

  void _insertRow(int index, [List<String>? cells]) {
    // Undo may come after the table changed shape, so the place and the
    // cells are fitted to the table as it is now.
    final at = index.clamp(0, _table.rowCount);
    setState(() {
      _table.insertRow(at);
      if (cells != null) {
        _table.rows[at].setAll(0, _fitted(cells, _table.columnCount));
      }
      _rowIds.insert(at, _nextId++);
    });
    _changed();
    if (cells == null) _focusCell(at, 0);
  }

  void _insertColumn(int index, [List<String>? cells]) {
    final at = index.clamp(0, _table.columnCount);
    setState(() {
      _table.insertColumn(at);
      if (cells != null) {
        final fitted = _fitted(cells, _table.rowCount);
        for (var r = 0; r < _table.rowCount; r++) {
          _table.rows[r][at] = fitted[r];
        }
      }
      _columnIds.insert(at, _nextId++);
    });
    _changed();
    if (cells == null) _focusCell(_focusedRow, at);
  }

  /// [cells] cut or filled up with empty ones to [length].
  static List<String> _fitted(List<String> cells, int length) => [
    for (var i = 0; i < length; i++) i < cells.length ? cells[i] : '',
  ];

  void _deleteRow(int index) {
    final id = _rowIds[index];
    final cells = _table.removeRow(index);
    if (cells == null) return;
    setState(() {
      _rowIds.removeAt(index);
      for (final c in _columnIds) {
        _forgetCell((id, c));
      }
    });
    _changed();
    _focusCell(math.min(index, _table.rowCount - 1), _focusedColumn);
    _offerUndo('Row deleted', () => _insertRow(index, cells));
  }

  void _deleteColumn(int index) {
    final id = _columnIds[index];
    final cells = _table.removeColumn(index);
    if (cells == null) return;
    setState(() {
      _columnIds.removeAt(index);
      for (final r in _rowIds) {
        _forgetCell((r, id));
      }
    });
    _changed();
    _focusCell(_focusedRow, math.min(index, _table.columnCount - 1));
    _offerUndo('Column deleted', () => _insertColumn(index, cells));
  }

  void _toggleHeader() {
    setState(() => _table.header = !_table.header);
    _changed();
  }

  void _offerUndo(String message, VoidCallback undo) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        persist: keepUndoBar(context),
        showCloseIcon: keepUndoBar(context),
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            if (mounted) undo();
          },
        ),
      ),
    );
  }

  /// Each column's width: its longest text, kept between the minimum and
  /// maximum. Only columns that changed are measured again.
  List<double> _columnWidths(TextStyle body, TextStyle header) {
    final widths = _widths;
    if (widths != null && widths.length == _table.columnCount) {
      for (final c in _staleColumns) {
        if (c < widths.length) widths[c] = _measure(c, body, header);
      }
      _staleColumns.clear();
      return widths;
    }
    _staleColumns.clear();
    return _widths = [
      for (var c = 0; c < _table.columnCount; c++) _measure(c, body, header),
    ];
  }

  double _measure(int column, TextStyle body, TextStyle header) {
    final scale = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    var widest = 0.0;
    for (var r = 0; r < _table.rowCount; r++) {
      final painter = TextPainter(
        text: TextSpan(
          text: _table.rows[r][column],
          style: r == 0 && _table.header ? header : body,
        ),
        textDirection: direction,
        textScaler: scale,
        maxLines: 1,
      )..layout();
      widest = math.max(widest, painter.width);
      painter.dispose();
    }
    // Room for the padding and the cursor.
    return (widest + TableBlockEditor.cellPadding.horizontal + 4).clamp(
      TableBlockEditor.minColumnWidth,
      TableBlockEditor.maxColumnWidth,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = theme.textTheme.bodyLarge!;
    final header = body.copyWith(fontWeight: FontWeight.w600);
    final widths = _columnWidths(body, header);
    final line = theme.colorScheme.outlineVariant;

    Widget table(List<double> widths) => Table(
      key: const Key('table-grid'),
      defaultColumnWidth: const FixedColumnWidth(
        TableBlockEditor.minColumnWidth,
      ),
      columnWidths: {
        for (var c = 0; c < widths.length; c++) c: FixedColumnWidth(widths[c]),
      },
      border: TableBorder.all(
        color: line,
        borderRadius: BorderRadius.circular(8),
      ),
      children: [
        for (var r = 0; r < _table.rowCount; r++)
          TableRow(
            key: ValueKey(_rowIds[r]),
            decoration: r == 0 && _table.header
                ? BoxDecoration(
                    color: theme.colorScheme.secondaryContainer.withValues(
                      alpha: 0.5,
                    ),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(8),
                    ),
                  )
                : null,
            children: [
              for (var c = 0; c < _table.columnCount; c++)
                _cell(r, c, r == 0 && _table.header ? header : body),
            ],
          ),
      ],
    );

    return Padding(
      // A little room between the table's border and the block's tint.
      padding: const EdgeInsets.all(TableBlockEditor.margin),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final total = widths.fold(0.0, (a, b) => a + b);
          final overflows = total > constraints.maxWidth;
          final grid = SingleChildScrollView(
            key: const Key('table-scroll'),
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            child: table(
              overflows ? widths : _stretch(widths, constraints.maxWidth),
            ),
          );
          if (!overflows) return grid;
          // Fades the edges that have more of the table beyond them. Only
          // the fade follows the scrolling; the grid is not rebuilt.
          return ListenableBuilder(
            listenable: _scroll,
            child: grid,
            builder: (context, grid) {
              final atStart = !_scroll.hasClients || _scroll.offset <= 0;
              final atEnd =
                  _scroll.hasClients &&
                  _scroll.offset >= _scroll.position.maxScrollExtent - 1;
              return ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (rect) => LinearGradient(
                  colors: [
                    atStart ? Colors.white : Colors.transparent,
                    Colors.white,
                    Colors.white,
                    atEnd ? Colors.white : Colors.transparent,
                  ],
                  stops: [0, 24 / rect.width, 1 - 32 / rect.width, 1],
                ).createShader(rect),
                child: grid,
              );
            },
          );
        },
      ),
    );
  }

  /// Widens [widths] to fill [available], keeping their proportions, so a
  /// narrow table is as wide as the note.
  static List<double> _stretch(List<double> widths, double available) {
    final total = widths.fold(0.0, (a, b) => a + b);
    if (total <= 0 || !available.isFinite || total >= available) {
      return widths;
    }
    final scale = available / total;
    return [for (final w in widths) w * scale];
  }

  Widget _cell(int row, int column, TextStyle style) {
    // Rows and columns may move before the callbacks run, so they look the
    // cell up again by its ids.
    final rowId = _rowIds[row];
    final columnId = _columnIds[column];
    return Semantics(
      label: _cellLabel(row, column),
      child: _cellField(row, column, rowId, columnId, style),
    );
  }

  /// What a screen reader says about a cell before its text, so that it
  /// makes sense on its own: "Plan, row 2", or "Column 2 header".
  String _cellLabel(int row, int column) {
    final header = _table.header;
    if (header && row == 0) return 'Column ${column + 1} header';
    final name = header ? _table.rows[0][column].trim() : '';
    final number = header ? row : row + 1;
    return name.isEmpty
        ? 'Row $number, column ${column + 1}'
        : '$name, row $number';
  }

  Widget _cellField(
    int row,
    int column,
    int rowId,
    int columnId,
    TextStyle style,
  ) {
    return TextField(
      key: ValueKey(('table-cell', rowId, columnId)),
      controller: _controller(row, column),
      focusNode: _focusNode(row, column),
      maxLines: null,
      // Text, not multiline, so the keyboard shows Next instead of Enter.
      keyboardType: TextInputType.text,
      textInputAction: TextInputAction.next,
      textCapitalization: TextCapitalization.sentences,
      style: style,
      decoration: const InputDecoration(
        border: InputBorder.none,
        isDense: true,
        contentPadding: TableBlockEditor.cellPadding,
      ),
      onChanged: (value) {
        final r = _rowIds.indexOf(rowId);
        final c = _columnIds.indexOf(columnId);
        if (r < 0 || c < 0) return;
        _table.rows[r][c] = value;
        widget.onChanged();
        // The column may need to grow or shrink.
        setState(() => _staleColumns.add(c));
      },
      onSubmitted: (_) {
        final r = _rowIds.indexOf(rowId);
        final c = _columnIds.indexOf(columnId);
        if (r >= 0 && c >= 0) _next(r, c);
      },
    );
  }
}

/// Row, column and header buttons for the table being edited. Sits above
/// the keyboard, like the formatting bar of text blocks.
class TableBar extends StatelessWidget {
  const TableBar({super.key, required this.editing});

  final TableEditing editing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget action(
      Key key,
      IconData icon,
      String tooltip,
      VoidCallback? onPressed,
    ) => IconButton(
      key: key,
      tooltip: tooltip,
      icon: Icon(icon, size: 20),
      color: theme.colorScheme.onSurfaceVariant,
      visualDensity: VisualDensity.compact,
      onPressed: onPressed,
    );
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(left: 8, right: 2),
      child: Center(
        child: Text(
          text,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );

    // Tapping the bar must not count as tapping outside the text field.
    return TextFieldTapRegion(
      child: Material(
        color: theme.colorScheme.surfaceContainer,
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 48,
            child: ListenableBuilder(
              listenable: editing,
              builder: (context, _) => ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                children: [
                  label('Row'),
                  action(
                    const Key('table-add-row'),
                    Icons.add,
                    'Add row below',
                    editing.addRowBelow,
                  ),
                  action(
                    const Key('table-delete-row'),
                    Icons.delete_outline,
                    'Delete row',
                    editing.canDeleteRow ? editing.deleteRow : null,
                  ),
                  const VerticalDivider(indent: 14, endIndent: 14, width: 16),
                  label('Column'),
                  action(
                    const Key('table-add-column'),
                    Icons.add,
                    'Add column to the right',
                    editing.addColumnRight,
                  ),
                  action(
                    const Key('table-delete-column'),
                    Icons.delete_outline,
                    'Delete column',
                    editing.canDeleteColumn ? editing.deleteColumn : null,
                  ),
                  const VerticalDivider(indent: 14, endIndent: 14, width: 16),
                  Center(
                    child: FilterChip(
                      key: const Key('table-header'),
                      label: const Text('Header'),
                      selected: editing.header,
                      onSelected: (_) => editing.toggleHeader(),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
