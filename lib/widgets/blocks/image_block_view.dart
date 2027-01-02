// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';

import '../../models/block.dart';
import 'image_bytes_cache.dart';
import 'image_viewer.dart';

/// Whether [focus] belongs to a text field.
bool _isEditingText(FocusNode? focus) =>
    focus?.context?.findAncestorWidgetOfExactType<EditableText>() != null;

/// Shows an image block: its pictures, and its caption under them when it
/// has one.
///
/// One picture is shown at the note's width. Two share the width as square
/// halves. Three or more are a row of square thirds; with more than three,
/// the third thumbnail is dimmed and says how many more there are. Tap a
/// picture to see it full screen, where one can swipe through them all and
/// zoom.
///
/// Press and hold a picture, or tap the caption, to make the block the one
/// being edited, so that it can be moved or deleted, get more pictures or
/// a caption, from the title bar. The caption field shows only when there
/// is a caption, or when [editCaption] asks for one.
class ImageBlockView extends StatefulWidget {
  const ImageBlockView({
    super.key,
    required this.block,
    required this.loadImage,
    required this.onChanged,
    this.onDelete,
    this.onAddImages,
    this.editCaption = false,
  });

  final ImageBlock block;
  final ImageLoader loadImage;
  final VoidCallback onChanged;

  /// Deletes the block, when its only picture is deleted in the viewer.
  final VoidCallback? onDelete;

  /// Asks for more pictures for this block, from the viewer.
  final Future<void> Function()? onAddImages;

  /// Shows the caption field, even when empty, and puts the cursor in it.
  final bool editCaption;

  /// A single picture is no taller than this in the note, so one tall photo
  /// does not fill the whole screen.
  static const maxHeight = 420.0;

  /// How many thumbnails fit in the row.
  static const maxThumbnails = 3;

  /// How many thumbnails share the row for [count] pictures: two pictures
  /// take half the width each, more take a third.
  static int columnsFor(int count) => count == 2 ? 2 : maxThumbnails;

  /// Space between thumbnails.
  static const gap = 4.0;

  @override
  State<ImageBlockView> createState() => _ImageBlockViewState();
}

class _ImageBlockViewState extends State<ImageBlockView> {
  late final TextEditingController _caption = TextEditingController(
    text: widget.block.caption,
  );
  final FocusNode _captionFocus = FocusNode(debugLabel: 'image caption');

  /// Takes focus when a picture is held, so the block becomes the one
  /// being edited even though it has no text field to tap.
  final FocusNode _selectFocus = FocusNode(debugLabel: 'image block');

  @override
  void initState() {
    super.initState();
    _captionFocus.addListener(_captionFocusChanged);
    if (widget.editCaption) _focusCaptionSoon();
  }

  @override
  void didUpdateWidget(ImageBlockView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.editCaption && !oldWidget.editCaption) _focusCaptionSoon();
  }

  /// The field appears in this frame; focus it once it is built.
  void _focusCaptionSoon() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _caption.selection = TextSelection.collapsed(
        offset: _caption.text.length,
      );
      _captionFocus.requestFocus();
    });
  }

  /// An empty caption field goes away once it is left.
  void _captionFocusChanged() {
    if (!_captionFocus.hasFocus) setState(() {});
  }

  void _select() {
    unawaited(HapticFeedback.selectionClick());
    _selectFocus.requestFocus();
  }

  /// Reads a picture through [ImageBytesCache].
  Future<Uint8List?> _load(String file) =>
      ImageBytesCache.load(file, widget.loadImage);

  @override
  void dispose() {
    _caption.dispose();
    _captionFocus.dispose();
    _selectFocus.dispose();
    super.dispose();
  }

  String _heroTag(ImageItem item) => '${widget.block.id}/${item.file}';

  Future<void> _openViewer(int index) async {
    // Closing a route gives focus back to the last field that had it, even
    // after editing was done; that would open the keyboard. Only let that
    // happen if a field was being edited when the viewer opened.
    final wasEditing = _isEditingText(FocusManager.instance.primaryFocus);
    // With reduced motion, the viewer opens and closes at once, and the
    // picture doesn't fly into place.
    final motion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 300);
    await Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        transitionDuration: motion,
        reverseTransitionDuration: motion,
        barrierColor: Colors.black,
        pageBuilder: (context, animation, _) => FadeTransition(
          opacity: animation,
          child: ImageViewer(
            block: widget.block,
            initialIndex: index,
            loadImage: _load,
            heroTag: _heroTag,
            // Undo on the viewer's "Picture removed" bar can come after
            // the viewer has closed, so the block redraws itself too.
            onChanged: () {
              widget.onChanged();
              if (mounted) setState(() {});
            },
            onDeleteBlock: widget.onDelete,
            onAddImages: widget.onAddImages,
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (!wasEditing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final focus = FocusManager.instance.primaryFocus;
        if (_isEditingText(focus)) focus!.unfocus();
      });
    }
    // A picture may have been removed there.
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final images = widget.block.images;
    final showCaption =
        widget.editCaption ||
        _captionFocus.hasFocus ||
        widget.block.caption.trim().isNotEmpty;
    return TapRegion(
      // Tapping anywhere else ends the selection, as it would for a text
      // field; the title bar's buttons are in the same group, so they do
      // not.
      groupId: EditableText,
      onTapOutside: (_) {
        if (_selectFocus.hasFocus) _selectFocus.unfocus();
      },
      child: Focus(
        focusNode: _selectFocus,
        skipTraversal: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Lines the pictures up with the text of text blocks.
            const SizedBox(height: 8),
            if (images.length == 1)
              _single(theme, images.single)
            else
              _row(theme, images),
            if (showCaption)
              TextField(
                key: const Key('image-caption'),
                controller: _caption,
                focusNode: _captionFocus,
                maxLines: null,
                textCapitalization: TextCapitalization.sentences,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                decoration: const InputDecoration(
                  hintText: 'Add a caption',
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(vertical: 10),
                ),
                onChanged: (value) {
                  widget.block.caption = value;
                  widget.onChanged();
                },
              )
            else
              const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  /// Loads [item]'s picture and shows it with [builder], or [placeholder]
  /// while it loads and, with missing true, when its file isn't there.
  Widget _loadPicture(
    ImageItem item, {
    required Widget Function({required bool missing}) placeholder,
    required Widget Function(Uint8List bytes) builder,
  }) {
    return FutureBuilder<Uint8List?>(
      future: _load(item.file),
      initialData: ImageBytesCache.peek(item.file),
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes != null) return builder(bytes);
        return placeholder(
          missing: snapshot.connectionState == ConnectionState.done,
        );
      },
    );
  }

  Widget _single(ThemeData theme, ImageItem item) {
    return _loadPicture(
      item,
      placeholder: ({required missing}) =>
          _placeholder(theme, item, missing ? 'This picture is missing' : null),
      builder: (bytes) {
        return Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxHeight: ImageBlockView.maxHeight,
            ),
            child: _tappable(
              index: 0,
              child: Hero(
                tag: _heroTag(item),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(
                    bytes,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    errorBuilder: (context, _, _) => _placeholder(
                      theme,
                      item,
                      'This picture can’t be shown',
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _row(ThemeData theme, List<ImageItem> images) {
    final shown = images.length.clamp(0, ImageBlockView.maxThumbnails);
    final more = images.length - shown;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = ImageBlockView.columnsFor(images.length);
        final side =
            (constraints.maxWidth - ImageBlockView.gap * (columns - 1)) /
            columns;
        final pixels = (side * MediaQuery.devicePixelRatioOf(context)).round();
        return Row(
          children: [
            for (var i = 0; i < shown; i++) ...[
              if (i > 0) const SizedBox(width: ImageBlockView.gap),
              SizedBox.square(
                dimension: side,
                child: _thumbnail(
                  theme,
                  images[i],
                  index: i,
                  cacheSize: pixels,
                  more: i == shown - 1 ? more : 0,
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _thumbnail(
    ThemeData theme,
    ImageItem item, {
    required int index,
    required int cacheSize,
    required int more,
  }) {
    final radius = BorderRadius.circular(8);
    Widget empty([IconData? icon]) => DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: radius,
      ),
      child: icon == null
          ? null
          : Icon(icon, color: theme.colorScheme.onSurfaceVariant),
    );
    final picture = _loadPicture(
      item,
      placeholder: ({required missing}) =>
          empty(missing ? Icons.broken_image_outlined : null),
      builder: (bytes) {
        return Hero(
          tag: _heroTag(item),
          child: ClipRRect(
            borderRadius: radius,
            child: Image.memory(
              bytes,
              fit: BoxFit.cover,
              // Decode at thumbnail size, not the full picture. Only one
              // side is given, so the picture keeps its shape.
              cacheWidth: (item.aspectRatio ?? 1) <= 1 ? cacheSize : null,
              cacheHeight: (item.aspectRatio ?? 1) > 1 ? cacheSize : null,
              gaplessPlayback: true,
              errorBuilder: (context, _, _) =>
                  empty(Icons.broken_image_outlined),
            ),
          ),
        );
      },
    );
    return _tappable(
      index: index,
      more: more,
      child: Stack(
        fit: StackFit.expand,
        children: [
          picture,
          if (more > 0)
            DecoratedBox(
              key: const Key('more-pictures'),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.5),
                borderRadius: radius,
              ),
              child: Center(
                child: Text(
                  '+$more',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: Colors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tappable({required int index, int more = 0, required Widget child}) {
    final count = widget.block.images.length;
    final caption = widget.block.caption.trim();
    final label = [
      if (count > 1) 'Picture ${index + 1} of $count' else 'Picture',
      if (more > 0) '$more more',
      if (caption.isNotEmpty) caption,
    ].join(', ');
    return Semantics(
      image: true,
      button: true,
      label: label,
      hint: 'Tap to view full screen',
      child: GestureDetector(
        key: Key('image-block-picture-$index'),
        onTap: () => _openViewer(index),
        onLongPress: _select,
        child: child,
      ),
    );
  }

  Widget _placeholder(ThemeData theme, ImageItem item, String? message) {
    final ratio = item.aspectRatio ?? 4 / 3;
    return LayoutBuilder(
      builder: (context, constraints) {
        var width = constraints.maxWidth;
        var height = width / ratio;
        if (height > ImageBlockView.maxHeight) {
          height = ImageBlockView.maxHeight;
          width = height * ratio;
        }
        return Align(
          alignment: Alignment.centerLeft,
          child: Container(
            width: width,
            height: message == null ? height : null,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: message == null
                ? null
                : Row(
                    children: [
                      Icon(
                        Icons.broken_image_outlined,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          message,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}
