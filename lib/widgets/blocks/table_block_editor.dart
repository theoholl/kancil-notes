// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart' show RenderTable;
import 'package:material_ui/material_ui.dart';

import '../../models/block.dart';
import '../undo_bar.dart';

/// Edits a table block in place: each cell is its own standard text field.
///
/// The keyboard's Next key moves to the next cell, row by row; on the last
/// cell it adds a row. While a cell has focus, its row and column are
/// tinted and each gets a small tab on the table's edge; a tab opens a
/// menu to add, move or delete that row or column. Dashed buttons below
/// the table add a row or a column at the end.
///
/// Columns are as wide as their longest text, between [minColumnWidth] and
/// [maxColumnWidth]; longer text wraps. A table narrower than the note is
/// widened to fill it. A table wider than the note scrolls sideways, with
/// a fade at the edge that has more.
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

  /// Whether one of this table's cells has focus.
  bool _editing = false;

  final GlobalKey _gridKey = GlobalKey(debugLabel: 'table grid');

  /// Where each row sits in the grid, measured after layout while a cell
  /// has focus. Places the row tab and the tint.
  List<Rect> _rowBoxes = const [];
  bool _measureScheduled = false;

  final MenuController _rowMenu = MenuController();
  final MenuController _columnMenu = MenuController();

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
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The theme or the text size may have changed.
    _widths = null;
  }

  @override
  void didUpdateWidget(TableBlockEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    _widths = null;
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    for (final f in _focusNodes.values) {
      f.dispose();
    }
    _scroll.dispose();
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
    if (node.hasFocus) {
      final row = _rowIds.indexOf(key.$1);
      final column = _columnIds.indexOf(key.$2);
      if (row < 0 || column < 0) return;
      setState(() {
        if (row != _focusedRow || column != _focusedColumn) _closeMenus();
        _focusedRow = row;
        _focusedColumn = column;
        _editing = true;
      });
    } else if (_editing && !_focusNodes.values.any((n) => n.hasFocus)) {
      // Another cell of this table may be taking focus right after; only
      // let go once none has it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_editing) return;
        if (!_focusNodes.values.any((n) => n.hasFocus)) {
          _closeMenus();
          setState(() => _editing = false);
        }
      });
    }
  }

  void _closeMenus() {
    if (_rowMenu.isOpen) _rowMenu.close();
    if (_columnMenu.isOpen) _columnMenu.close();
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
      // The focused cell keeps its focus but moves down a row.
      if (at <= _focusedRow) _focusedRow++;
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
      if (at <= _focusedColumn) _focusedColumn++;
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

  /// Moves the focused row by [by] rows; its cell keeps the cursor.
  void _moveRow(int by) {
    final from = _focusedRow;
    final to = from + by;
    if (to < 0 || to >= _table.rowCount) return;
    setState(() {
      _table.moveRow(from, to);
      _rowIds.insert(to, _rowIds.removeAt(from));
      _focusedRow = to;
    });
    _changed();
    _keepFocus();
  }

  /// Moves the focused column by [by] columns; its cell keeps the cursor.
  void _moveColumn(int by) {
    final from = _focusedColumn;
    final to = from + by;
    if (to < 0 || to >= _table.columnCount) return;
    setState(() {
      _table.moveColumn(from, to);
      _columnIds.insert(to, _columnIds.removeAt(from));
      _focusedColumn = to;
    });
    _changed();
    _keepFocus();
  }

  /// Gives the focused cell its focus back if moving it lost it.
  void _keepFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final node = _focusNode(_focusedRow, _focusedColumn);
      if (!node.hasFocus) node.requestFocus();
    });
  }

  /// Asks for the rows' places once this frame is laid out.
  void _scheduleMeasure() {
    if (_measureScheduled) return;
    _measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureScheduled = false;
      if (!mounted) return;
      final grid = _gridKey.currentContext?.findRenderObject();
      if (grid is! RenderTable || !grid.hasSize) return;
      final boxes = [for (var r = 0; r < grid.rows; r++) grid.getRowBox(r)];
      if (!listEquals(boxes, _rowBoxes)) setState(() => _rowBoxes = boxes);
    });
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
    final colors = theme.colorScheme;
    final body = theme.textTheme.bodyLarge!;
    final header = body.copyWith(fontWeight: FontWeight.w600);
    final widths = _columnWidths(body, header);
    final line = colors.outlineVariant;
    const margin = TableBlockEditor.margin;
    // A row or column may have just gone.
    final editing =
        _editing &&
        _focusedRow < _table.rowCount &&
        _focusedColumn < _table.columnCount;
    // The heading line also needs the first row's height.
    if (editing || _table.header) _scheduleMeasure();
    final headingBottom = _table.header && _rowBoxes.isNotEmpty
        ? _rowBoxes.first.bottom
        : null;
    final rowBox = editing && _focusedRow < _rowBoxes.length
        ? _rowBoxes[_focusedRow]
        : null;

    Widget table(List<double> widths) => Table(
      key: _gridKey,
      defaultColumnWidth: const FixedColumnWidth(
        TableBlockEditor.minColumnWidth,
      ),
      columnWidths: {
        for (var c = 0; c < widths.length; c++) c: FixedColumnWidth(widths[c]),
      },
      border: TableBorder.all(
        color: line,
        borderRadius: BorderRadius.circular(_FocusPainter.cornerRadius),
      ),
      children: [
        for (var r = 0; r < _table.rowCount; r++)
          TableRow(
            key: ValueKey(_rowIds[r]),
            decoration: r == 0 && _table.header
                ? BoxDecoration(
                    // Deeper than the highlight, so the two never mix up.
                    color: colors.secondaryContainer,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(_FocusPainter.cornerRadius),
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

    /// The grid with its tint, outline and column tab, inside the margin
    /// so that the tab is not cut off by the sideways scrolling.
    Widget content(List<double> widths) {
      var left = 0.0;
      for (var c = 0; c < _focusedColumn && c < widths.length; c++) {
        left += widths[c];
      }
      final column = editing
          ? Rect.fromLTWH(left, 0, widths[_focusedColumn], 0)
          : null;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.all(margin),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(_FocusPainter.cornerRadius),
              child: CustomPaint(
                painter: column == null
                    ? null
                    : _FocusPainter(
                        column: column,
                        row: rowBox,
                        tint: colors.secondaryContainer.withValues(alpha: 0.35),
                        paper: colors.surfaceContainerLowest,
                      ),
                foregroundPainter: column == null || rowBox == null
                    ? null
                    : _FocusPainter(
                        column: column,
                        row: rowBox,
                        outline: colors.primary,
                      ),
                child: CustomPaint(
                  foregroundPainter: headingBottom == null
                      ? null
                      : _HeadingLinePainter(
                          y: headingBottom,
                          color: colors.primary.withValues(alpha: 0.4),
                        ),
                  child: KeyedSubtree(
                    key: const Key('table-grid'),
                    child: table(widths),
                  ),
                ),
              ),
            ),
          ),
          if (column != null)
            Positioned(
              left: margin + column.center.dx - _Tab.reach / 2,
              top: 0,
              child: _columnTab(),
            ),
        ],
      );
    }

    final grid = LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth - 2 * margin;
        final total = widths.fold(0.0, (a, b) => a + b);
        final overflows = total > available;
        final fitted = overflows ? widths : _stretch(widths, available);
        final grid = SingleChildScrollView(
          key: const Key('table-scroll'),
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          child: content(fitted),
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
                stops: [
                  0,
                  (margin + 24) / rect.width,
                  1 - (margin + 32) / rect.width,
                  1,
                ],
              ).createShader(rect),
              child: grid,
            );
          },
        );
      },
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            grid,
            // Stays at the left edge when the table scrolls sideways.
            if (editing && rowBox != null)
              Positioned(
                left: 0,
                top: margin + rowBox.center.dy - _Tab.reach / 2,
                child: _rowTab(),
              ),
          ],
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: editing
              ? TextFieldTapRegion(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      margin,
                      0,
                      margin,
                      margin,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _AddButton(
                            key: const Key('table-add-row'),
                            label: 'Row',
                            tooltip: 'Add a row at the end',
                            onPressed: () => _insertRow(_table.rowCount),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _AddButton(
                          key: const Key('table-add-column'),
                          label: 'Column',
                          tooltip: 'Add a column at the end',
                          onPressed: () => _insertColumn(_table.columnCount),
                        ),
                      ],
                    ),
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }

  /// What a menu calls the focused row: its first words, or its number.
  String _rowName() {
    final row = _focusedRow;
    if (_table.header && row == 0) return 'Heading row';
    final first = _table.rows[row].firstWhere(
      (c) => c.trim().isNotEmpty,
      orElse: () => '',
    );
    return first.isEmpty ? 'Row ${_rowNumber(row)}' : 'Row “${first.trim()}”';
  }

  /// What a menu calls the focused column: its heading, or its number.
  String _columnName() {
    final column = _focusedColumn;
    final name = _table.header ? _table.rows[0][column].trim() : '';
    return name.isEmpty ? 'Column ${column + 1}' : 'Column “$name”';
  }

  Widget _rowTab() {
    final row = _focusedRow;
    final last = _table.rowCount - 1;
    return _TabMenu(
      key: const Key('table-row-tab'),
      controller: _rowMenu,
      axis: Axis.vertical,
      title: _rowName(),
      semanticLabel: '${_rowName()}, options',
      cellFocus: _focusNode(row, _focusedColumn),
      children: [
        _menuItem(
          const Key('table-add-row-above'),
          _Pictogram.rowAbove,
          'Add row above',
          () => _insertRow(row),
        ),
        _menuItem(
          const Key('table-add-row-below'),
          _Pictogram.rowBelow,
          'Add row below',
          () => _insertRow(row + 1),
        ),
        _MovePair(
          controller: _rowMenu,
          back: (
            const Key('table-move-row-up'),
            Icons.arrow_upward,
            'Move up',
            row > 0 ? () => _moveRow(-1) : null,
          ),
          forward: (
            const Key('table-move-row-down'),
            Icons.arrow_downward,
            'Move down',
            row < last ? () => _moveRow(1) : null,
          ),
        ),
        if (row == 0)
          _menuItem(
            const Key('table-header'),
            _Pictogram.heading,
            'Heading row',
            _toggleHeader,
            checked: _table.header,
          ),
        const Divider(height: 9, indent: 8, endIndent: 8),
        _menuItem(
          const Key('table-delete-row'),
          _Pictogram.deleteRow,
          'Delete row',
          last > 0 ? () => _deleteRow(row) : null,
          danger: true,
        ),
      ],
    );
  }

  Widget _columnTab() {
    final column = _focusedColumn;
    final last = _table.columnCount - 1;
    return _TabMenu(
      key: const Key('table-column-tab'),
      controller: _columnMenu,
      axis: Axis.horizontal,
      title: _columnName(),
      semanticLabel: '${_columnName()}, options',
      cellFocus: _focusNode(_focusedRow, column),
      children: [
        _menuItem(
          const Key('table-add-column-left'),
          _Pictogram.columnLeft,
          'Add column left',
          () => _insertColumn(column),
        ),
        _menuItem(
          const Key('table-add-column-right'),
          _Pictogram.columnRight,
          'Add column right',
          () => _insertColumn(column + 1),
        ),
        _MovePair(
          controller: _columnMenu,
          back: (
            const Key('table-move-column-left'),
            Icons.arrow_back,
            'Move left',
            column > 0 ? () => _moveColumn(-1) : null,
          ),
          forward: (
            const Key('table-move-column-right'),
            Icons.arrow_forward,
            'Move right',
            column < last ? () => _moveColumn(1) : null,
          ),
        ),
        const Divider(height: 9, indent: 8, endIndent: 8),
        _menuItem(
          const Key('table-delete-column'),
          _Pictogram.deleteColumn,
          'Delete column',
          last > 0 ? () => _deleteColumn(column) : null,
          danger: true,
        ),
      ],
    );
  }

  Widget _menuItem(
    Key key,
    _Pictogram picture,
    String label,
    VoidCallback? onPressed, {
    bool danger = false,
    bool? checked,
  }) {
    final colors = Theme.of(context).colorScheme;
    final color = danger ? colors.error : colors.primary;
    return MenuItemButton(
      key: key,
      onPressed: onPressed,
      leadingIcon: _PictogramIcon(
        picture: picture,
        color: onPressed == null ? colors.outlineVariant : color,
        lines: colors.outlineVariant,
      ),
      trailingIcon: checked == null
          ? null
          : Icon(
              checked ? Icons.check : null,
              size: 20,
              color: colors.primary,
              semanticLabel: checked ? 'On' : 'Off',
            ),
      style: MenuItemButton.styleFrom(
        foregroundColor: danger ? colors.error : null,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        minimumSize: const Size(0, 48),
      ),
      child: Text(label),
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
    final number = _rowNumber(row);
    return name.isEmpty
        ? 'Row $number, column ${column + 1}'
        : '$name, row $number';
  }

  /// The number people know [row] by: the heading row isn't counted.
  int _rowNumber(int row) => _table.header ? row : row + 1;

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

/// Sizes of a row or column tab.
abstract final class _Tab {
  /// The tab's touch area along the table's edge.
  static const reach = 48.0;

  /// The touch area across the edge: the margin and a little of the cells.
  static const depth = 24.0;

  /// The visible pill, along and across the edge.
  static const pillLength = 30.0;
  static const pillThickness = 14.0;
}

/// A small pill on the table's edge for the focused row or column, and the
/// menu it opens.
class _TabMenu extends StatelessWidget {
  const _TabMenu({
    super.key,
    required this.controller,
    required this.axis,
    required this.title,
    required this.semanticLabel,
    required this.cellFocus,
    required this.children,
  });

  final MenuController controller;

  /// [Axis.horizontal] for a column tab on the top edge, vertical for a row
  /// tab on the left edge.
  final Axis axis;
  final String title;
  final String semanticLabel;
  final List<Widget> children;

  /// The focused cell. Opening the menu leaves the focus there, so the
  /// keyboard stays up.
  final FocusNode cellFocus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final across = axis == Axis.horizontal;
    final pillCenter = TableBlockEditor.margin;
    return MenuAnchor(
      controller: controller,
      childFocusNode: cellFocus,
      // Opens below the tab, so that its row or column stays in sight.
      alignmentOffset: const Offset(0, 4),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(colors.surfaceContainerLow),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
        elevation: const WidgetStatePropertyAll(6),
      ),
      menuChildren: [
        // Tapping the menu must not count as tapping outside the cell.
        TextFieldTapRegion(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 220, maxWidth: 260),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
                ...children,
              ],
            ),
          ),
        ),
      ],
      builder: (context, controller, _) {
        final open = controller.isOpen;
        final pill = AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: across ? _Tab.pillLength : _Tab.pillThickness,
          height: across ? _Tab.pillThickness : _Tab.pillLength,
          decoration: BoxDecoration(
            color: colors.primary,
            borderRadius: BorderRadius.circular(_Tab.pillThickness / 2),
            boxShadow: [
              if (open)
                BoxShadow(color: colors.primaryContainer, spreadRadius: 3),
            ],
          ),
          child: Icon(
            across ? Icons.more_horiz : Icons.more_vert,
            size: 14,
            color: colors.onPrimary,
          ),
        );
        return TextFieldTapRegion(
          child: Semantics(
            button: true,
            label: semanticLabel,
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => open ? controller.close() : controller.open(),
              child: SizedBox(
                width: across ? _Tab.reach : _Tab.depth,
                height: across ? _Tab.depth : _Tab.reach,
                child: Stack(
                  children: [
                    // The pill sits across the table's border.
                    Positioned(
                      left: across
                          ? (_Tab.reach - _Tab.pillLength) / 2
                          : pillCenter - _Tab.pillThickness / 2,
                      top: across
                          ? pillCenter - _Tab.pillThickness / 2
                          : (_Tab.reach - _Tab.pillLength) / 2,
                      child: pill,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Two rounded buttons side by side that move a row or column, then close
/// the menu.
class _MovePair extends StatelessWidget {
  const _MovePair({
    required this.controller,
    required this.back,
    required this.forward,
  });

  final MenuController controller;
  final (Key, IconData, String, VoidCallback?) back;
  final (Key, IconData, String, VoidCallback?) forward;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget button((Key, IconData, String, VoidCallback?) move, bool iconFirst) {
      final (key, icon, label, onPressed) = move;
      final style = FilledButton.styleFrom(
        backgroundColor: colors.secondaryContainer,
        foregroundColor: colors.onSecondaryContainer,
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        visualDensity: VisualDensity.compact,
      );
      void press() {
        controller.close();
        onPressed!();
      }

      return Expanded(
        child: Tooltip(
          message: label,
          child: FilledButton.icon(
            key: key,
            style: style,
            onPressed: onPressed == null ? null : press,
            iconAlignment: iconFirst ? IconAlignment.start : IconAlignment.end,
            icon: Icon(icon, size: 18),
            label: const Text('Move'),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
      child: Row(
        children: [
          button(back, true),
          const SizedBox(width: 6),
          button(forward, false),
        ],
      ),
    );
  }
}

/// A dashed, rounded button below the table that adds a row or a column.
class _AddButton extends StatelessWidget {
  const _AddButton({
    super.key,
    required this.label,
    required this.tooltip,
    required this.onPressed,
  });

  final String label;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final shape = BorderRadius.circular(10);
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onPressed,
            borderRadius: shape,
            canRequestFocus: false,
            child: CustomPaint(
              painter: _DashedBorderPainter(
                color: colors.outlineVariant,
                radius: 10,
              ),
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add, size: 18, color: colors.primary),
                    const SizedBox(width: 4),
                    Text(
                      label,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.75),
          Radius.circular(radius),
        ),
      );
    for (final metric in outline.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 9) {
        canvas.drawPath(metric.extractPath(d, d + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) =>
      old.color != color || old.radius != radius;
}

/// A warm line under the heading row, a little stronger than the grid's.
class _HeadingLinePainter extends CustomPainter {
  _HeadingLinePainter({required this.y, required this.color});

  /// Where the heading row ends, in the grid.
  final double y;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(
      Offset(0, y),
      Offset(size.width, y),
      Paint()
        ..color = color
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_HeadingLinePainter old) =>
      old.y != y || old.color != color;
}

/// Tints the focused row and column behind the grid, leaving the focused
/// cell clear; or, given [outline], draws a line around that cell.
class _FocusPainter extends CustomPainter {
  _FocusPainter({
    required this.column,
    this.row,
    this.tint,
    this.paper,
    this.outline,
  });

  /// The rounding of the table's corners.
  static const cornerRadius = 8.0;

  /// The column's left edge and width; its height is the grid's.
  final Rect column;
  final Rect? row;
  final Color? tint;

  /// The focused cell's color, with [tint].
  final Color? paper;
  final Color? outline;

  @override
  void paint(Canvas canvas, Size size) {
    final row = this.row;
    final column = Rect.fromLTRB(
      this.column.left,
      0,
      this.column.right,
      size.height,
    );
    final tint = this.tint;
    if (tint != null) {
      final paint = Paint()..color = tint;
      if (row == null) {
        canvas.drawRect(column, paint);
      } else {
        canvas.drawRect(
          Rect.fromLTRB(0, row.top, size.width, row.bottom),
          paint,
        );
        canvas.drawRect(
          Rect.fromLTRB(column.left, 0, column.right, row.top),
          paint,
        );
        canvas.drawRect(
          Rect.fromLTRB(column.left, row.bottom, column.right, size.height),
          paint,
        );
        // The focused cell stays clear, like paper.
        canvas.drawRect(
          Rect.fromLTRB(column.left, row.top, column.right, row.bottom),
          Paint()..color = paper!,
        );
      }
    }
    final outline = this.outline;
    if (outline != null && row != null) {
      // A cell in a corner of the table follows the table's rounded
      // corner, so the line keeps its width all the way round.
      const inset = 1.0;
      const cell = Radius.circular(3);
      const corner = Radius.circular(_FocusPainter.cornerRadius - inset);
      final top = row.top <= 0;
      final bottom = row.bottom >= size.height - 0.5;
      final left = column.left <= 0;
      final right = column.right >= size.width - 0.5;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(
            column.left,
            row.top,
            column.right,
            row.bottom,
          ).deflate(inset),
          topLeft: top && left ? corner : cell,
          topRight: top && right ? corner : cell,
          bottomLeft: bottom && left ? corner : cell,
          bottomRight: bottom && right ? corner : cell,
        ),
        Paint()
          ..color = outline
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_FocusPainter old) =>
      old.column != column ||
      old.row != row ||
      old.tint != tint ||
      old.paper != paper ||
      old.outline != outline;
}

/// The little table drawings in the row and column menus.
enum _Pictogram {
  rowAbove,
  rowBelow,
  columnLeft,
  columnRight,
  heading,
  deleteRow,
  deleteColumn,
}

class _PictogramIcon extends StatelessWidget {
  const _PictogramIcon({
    required this.picture,
    required this.color,
    required this.lines,
  });

  final _Pictogram picture;
  final Color color;
  final Color lines;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: const Size.square(24),
      painter: _PictogramPainter(picture, color, lines),
    ),
  );
}

class _PictogramPainter extends CustomPainter {
  _PictogramPainter(this.picture, this.color, this.lines);

  final _Pictogram picture;
  final Color color;
  final Color lines;

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on a 26 unit square, like the mockups.
    canvas.scale(size.width / 26);
    final line = Paint()
      ..color = lines
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final fill = Paint()..color = color;

    void grid(double x, double y, double w, double h, int rows, int cols) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, w, h),
          const Radius.circular(2),
        ),
        line,
      );
      for (var i = 1; i < rows; i++) {
        final ly = y + h * i / rows;
        canvas.drawLine(Offset(x, ly), Offset(x + w, ly), line);
      }
      for (var i = 1; i < cols; i++) {
        final lx = x + w * i / cols;
        canvas.drawLine(Offset(lx, y), Offset(lx, y + h), line);
      }
    }

    void band(double x, double y, double w, double h) => canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, w, h),
        const Radius.circular(2),
      ),
      fill,
    );

    void strike(Rect area, Offset from, Offset to) {
      canvas.drawRect(area, Paint()..color = color.withValues(alpha: 0.25));
      canvas.drawLine(
        from,
        to,
        Paint()
          ..color = color
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
    }

    switch (picture) {
      case _Pictogram.rowAbove:
        band(3, 2, 20, 6);
        grid(3, 10, 20, 14, 2, 3);
      case _Pictogram.rowBelow:
        grid(3, 2, 20, 14, 2, 3);
        band(3, 18, 20, 6);
      case _Pictogram.columnLeft:
        band(2, 3, 6, 20);
        grid(10, 3, 14, 20, 3, 2);
      case _Pictogram.columnRight:
        grid(2, 3, 14, 20, 3, 2);
        band(18, 3, 6, 20);
      case _Pictogram.heading:
        grid(3, 3, 20, 20, 3, 3);
        band(3, 3, 20, 6.6);
      case _Pictogram.deleteRow:
        grid(3, 3, 20, 20, 3, 3);
        strike(
          const Rect.fromLTWH(3, 9.7, 20, 6.6),
          const Offset(6, 13),
          const Offset(20, 13),
        );
      case _Pictogram.deleteColumn:
        grid(3, 3, 20, 20, 3, 3);
        strike(
          const Rect.fromLTWH(9.7, 3, 6.6, 20),
          const Offset(13, 6),
          const Offset(13, 20),
        );
    }
  }

  @override
  bool shouldRepaint(_PictogramPainter old) =>
      old.picture != picture || old.color != color || old.lines != lines;
}
