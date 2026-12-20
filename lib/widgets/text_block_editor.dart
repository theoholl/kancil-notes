import 'package:material_ui/material_ui.dart';

import '../models/block.dart';

/// Edits a plain text block with Flutter's standard text field, so the
/// platform keyboard, autocorrect and selection all work as usual.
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
  late final TextEditingController _controller = TextEditingController(
    text: widget.block.text,
  );
  final FocusNode _focusNode = FocusNode(debugLabel: 'text block');

  @override
  void initState() {
    super.initState();
    // TextField.autofocus does nothing when another field already has
    // focus, which is the usual case when adding a block, so ask directly.
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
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
    return TextField(
      controller: _controller,
      focusNode: _focusNode,
      maxLines: null,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
      style: theme.textTheme.bodyLarge,
      decoration: InputDecoration(
        hintText: 'Write something…',
        filled: true,
        fillColor: theme.colorScheme.surfaceContainerLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
      ),
      onChanged: (value) {
        widget.block.text = value;
        widget.onChanged();
      },
    );
  }
}
