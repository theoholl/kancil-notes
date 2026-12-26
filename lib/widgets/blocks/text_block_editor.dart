// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/block.dart';
import '../../models/inline_styles.dart';
import 'note_editing_scope.dart';
import 'styled_text_controller.dart';

/// Edits a text block with Flutter's standard text field, so the platform
/// keyboard, autocorrect and selection all work as usual. Parts of the
/// text can be bold or italic, and lines can be bullets.
class TextBlockEditor extends StatefulWidget {
  const TextBlockEditor({
    super.key,
    required this.block,
    required this.onChanged,
    this.autofocus = false,
  });

  final TextBlock block;
  final VoidCallback onChanged;
  final bool autofocus;

  @override
  State<TextBlockEditor> createState() => _TextBlockEditorState();
}

class _TextBlockEditorState extends State<TextBlockEditor> {
  late final StyledTextController _controller = StyledTextController(
    text: widget.block.text,
    styles: widget.block.styles,
  );
  final FocusNode _focusNode = FocusNode(debugLabel: 'text block');
  late int _savedRevision = _controller.revision;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_syncBlock);
    _focusNode.addListener(_focusChanged);
    // TextField.autofocus does nothing when another field already has
    // focus, which is the usual case when adding a block, so ask directly.
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
  }

  /// Copies text and styles to the block when either changed.
  void _syncBlock() {
    if (_controller.revision == _savedRevision) return;
    _savedRevision = _controller.revision;
    widget.block
      ..text = _controller.text
      ..styles = _controller.styleRanges;
    widget.onChanged();
  }

  /// While this block has focus, the note's formatting bar acts on its
  /// controller. The note clears the target when it removes a block.
  void _focusChanged() {
    final target = NoteEditingScope.maybeOf(context)?.formatTarget;
    if (target == null) return;
    if (_focusNode.hasFocus) {
      target.value = _controller;
    } else if (target.value == _controller) {
      target.value = null;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CallbackShortcuts(
      bindings: {
        for (final meta in [false, true]) ...{
          SingleActivator(
            LogicalKeyboardKey.keyB,
            control: !meta,
            meta: meta,
          ): () =>
              _controller.toggle(InlineStyle.bold),
          SingleActivator(
            LogicalKeyboardKey.keyI,
            control: !meta,
            meta: meta,
          ): () =>
              _controller.toggle(InlineStyle.italic),
          SingleActivator(
            LogicalKeyboardKey.digit8,
            control: !meta,
            meta: meta,
            shift: true,
          ): _controller.toggleBullets,
        },
      },
      child: TextField(
        controller: _controller,
        focusNode: _focusNode,
        maxLines: null,
        keyboardType: TextInputType.multiline,
        textCapitalization: TextCapitalization.sentences,
        style: theme.textTheme.bodyLarge,
        decoration: InputDecoration(
          hintText: 'Write something…',
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
        ),
      ),
    );
  }
}
