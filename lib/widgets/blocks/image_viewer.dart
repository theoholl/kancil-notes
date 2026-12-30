// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show Drag;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import '../../models/block.dart';
import '../system_bars.dart';
import '../undo_bar.dart';
import 'image_bytes_cache.dart';

/// The pictures of an image block on a black screen. Swipe to go from one
/// to the next; pinch or double tap to zoom. A button deletes the picture
/// shown (with undo); deleting the only picture deletes the block. Another
/// adds more pictures to the block.
class ImageViewer extends StatefulWidget {
  const ImageViewer({
    super.key,
    required this.block,
    required this.loadImage,
    required this.heroTag,
    required this.onChanged,
    this.onDeleteBlock,
    this.onAddImages,
    this.initialIndex = 0,
  });

  final ImageBlock block;
  final ImageLoader loadImage;
  final Object Function(ImageItem item) heroTag;
  final VoidCallback onChanged;

  /// Deletes the whole block, used when its only picture is deleted.
  final VoidCallback? onDeleteBlock;

  /// Asks for more pictures for the block.
  final Future<void> Function()? onAddImages;

  final int initialIndex;

  @override
  State<ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends State<ImageViewer> {
  late int _index = widget.initialIndex.clamp(0, _images.length - 1);
  late PageController _pages = PageController(initialPage: _index);

  List<ImageItem> get _images => widget.block.images;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  /// The page drag that a one-finger swipe on a picture is driving.
  Drag? _drag;

  /// Moves the pages along with a one-finger drag of [dx] pixels.
  void _swipeBy(double dx) {
    if (!_pages.hasClients) return;
    _drag ??= _pages.position.drag(DragStartDetails(), () => _drag = null);
    _drag?.update(
      DragUpdateDetails(
        globalPosition: Offset.zero,
        delta: Offset(dx, 0),
        primaryDelta: dx,
      ),
    );
  }

  /// Lets go of the pages: a quick or long enough drag turns to the next or
  /// previous picture, and a short slow one springs back.
  void _settlePage(double velocity) {
    final drag = _drag;
    _drag = null;
    drag?.end(
      DragEndDetails(
        velocity: Velocity(pixelsPerSecond: Offset(velocity, 0)),
        primaryVelocity: velocity,
      ),
    );
  }

  /// Turns to the picture [by] places on, if there is one: for the
  /// previous and next buttons, the arrow keys and screen readers, which
  /// can't make the swipe.
  void _turn(int by) {
    final to = _index + by;
    if (to < 0 || to >= _images.length || !_pages.hasClients) return;
    // Counted from here at once, so that a second press during the
    // animation goes one further.
    setState(() => _index = to);
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(to);
    } else {
      unawaited(
        _pages.animateToPage(
          to,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        ),
      );
    }
  }

  /// Asks for more pictures, then shows the first new one.
  Future<void> _addImages() async {
    final before = _images.length;
    await widget.onAddImages!();
    if (!mounted || _images.length == before) return;
    // A new controller starts on the new picture once the pages for it are
    // laid out; jumping the old one right away would stop at the old end.
    final old = _pages;
    setState(() {
      _index = before;
      _pages = PageController(initialPage: before);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  void _remove() {
    if (_images.length == 1) {
      // The last picture goes with its block; the note offers undo.
      final deleteBlock = widget.onDeleteBlock;
      if (deleteBlock == null) return;
      Navigator.of(context).pop();
      deleteBlock();
      return;
    }
    final index = _index;
    final item = _images[index];
    if (!widget.block.removeImage(index)) return;
    widget.onChanged();
    setState(() => _index = index.clamp(0, _images.length - 1));
    showUndoBar(context, 'Picture removed', () {
      widget.block.images.insert(
        index.clamp(0, widget.block.images.length),
        item,
      );
      widget.onChanged();
      if (!mounted) return;
      setState(() => _index = index);
      _pages.jumpToPage(index);
    }, duration: const Duration(seconds: 4));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final caption = widget.block.caption.trim();
    final count = _images.length;
    // With TalkBack or Switch Access a swipe can't turn the page, so the
    // viewer shows buttons for it.
    final showArrows = count > 1 && MediaQuery.accessibleNavigationOf(context);
    String pictureLabel(int i) => [
      if (count > 1) 'Picture ${i + 1} of $count' else 'Picture',
      if (caption.isNotEmpty) caption,
    ].join(', ');
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _turn(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _turn(1),
      },
      child: Focus(
        autofocus: true,
        child: _viewer(theme, caption, count, showArrows, pictureLabel),
      ),
    );
  }

  Widget _viewer(
    ThemeData theme,
    String caption,
    int count,
    bool showArrows,
    String Function(int) pictureLabel,
  ) {
    final viewer = Scaffold(
      backgroundColor: Colors.black,
      // Fills the screen even when nothing but the top bar sets its size.
      body: SizedBox.expand(
        child: Stack(
          children: [
            Positioned.fill(
              // A new controller needs a new scrollable, which would
              // otherwise keep the old position.
              child: KeyedSubtree(
                key: ObjectKey(_pages),
                child: PageView.builder(
                  key: const Key('image-pages'),
                  controller: _pages,
                  itemCount: count,
                  // Pages are turned by the pictures' own gestures (see
                  // _ZoomablePicture), so that a pinch is never taken for a
                  // swipe.
                  physics: const NeverScrollableScrollPhysics(),
                  onPageChanged: (i) => setState(() => _index = i),
                  itemBuilder: (context, i) {
                    final item = _images[i];
                    return Semantics(
                      image: true,
                      label: pictureLabel(i),
                      // A screen reader's scroll gesture turns the page.
                      onScrollLeft: i < count - 1 ? () => _turn(1) : null,
                      onScrollRight: i > 0 ? () => _turn(-1) : null,
                      child: _ZoomablePicture(
                        key: ValueKey(item.file),
                        bytes: widget.loadImage(item.file),
                        heroTag: widget.heroTag(item),
                        onSwipe: _swipeBy,
                        onSwipeEnd: _settlePage,
                      ),
                    );
                  },
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // The picture's own label says this to screen readers.
                    if (count > 1)
                      ExcludeSemantics(
                        child: Text(
                          '${_index + 1} / $count',
                          key: const Key('image-counter'),
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                      ),
                    Row(
                      children: [
                        IconButton(
                          key: const Key('close-image-viewer'),
                          tooltip: 'Close',
                          color: Colors.white,
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        const Spacer(),
                        if (widget.onAddImages != null)
                          IconButton(
                            key: const Key('viewer-add-pictures'),
                            tooltip: 'Add pictures',
                            color: Colors.white,
                            icon: const Icon(
                              Icons.add_photo_alternate_outlined,
                            ),
                            onPressed: _addImages,
                          ),
                        if (count > 1 || widget.onDeleteBlock != null)
                          IconButton(
                            key: const Key('remove-picture'),
                            tooltip: 'Delete this picture',
                            color: Colors.white,
                            icon: const Icon(Icons.delete_outline),
                            onPressed: _remove,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (showArrows)
              Align(
                alignment: Alignment.centerLeft,
                child: _ArrowButton(
                  key: const Key('previous-picture'),
                  tooltip: 'Previous picture',
                  icon: Icons.chevron_left,
                  onPressed: _index > 0 ? () => _turn(-1) : null,
                ),
              ),
            if (showArrows)
              Align(
                alignment: Alignment.centerRight,
                child: _ArrowButton(
                  key: const Key('next-picture'),
                  tooltip: 'Next picture',
                  icon: Icons.chevron_right,
                  onPressed: _index < count - 1 ? () => _turn(1) : null,
                ),
              ),
            if (caption.isNotEmpty)
              Align(
                alignment: Alignment.bottomCenter,
                child: IgnorePointer(
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(20, 32, 20, 20),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Colors.black87],
                      ),
                    ),
                    child: SafeArea(
                      top: false,
                      child: Text(
                        caption,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    // Light icons on the black, whatever the screen underneath asks for.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemBarsStyle(Brightness.dark),
      child: viewer,
    );
  }
}

/// A round button on the side of the viewer that turns the page.
class _ArrowButton extends StatelessWidget {
  const _ArrowButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: IconButton.filled(
        tooltip: tooltip,
        style: IconButton.styleFrom(
          backgroundColor: Colors.black54,
          foregroundColor: Colors.white,
          disabledBackgroundColor: Colors.black26,
          disabledForegroundColor: Colors.white38,
        ),
        icon: Icon(icon),
        onPressed: onPressed,
      ),
    );
  }
}

/// One picture in the viewer, which can be pinched to zoom and dragged.
/// Double tap zooms in and back out.
class _ZoomablePicture extends StatefulWidget {
  const _ZoomablePicture({
    super.key,
    required this.bytes,
    required this.heroTag,
    required this.onSwipe,
    required this.onSwipeEnd,
  });

  final Future<Uint8List?> bytes;
  final Object heroTag;

  /// A one-finger horizontal drag by this many pixels, when not zoomed.
  final ValueChanged<double> onSwipe;

  /// The drag ended at this horizontal velocity, in pixels per second.
  final ValueChanged<double> onSwipeEnd;

  @override
  State<_ZoomablePicture> createState() => _ZoomablePictureState();
}

class _ZoomablePictureState extends State<_ZoomablePicture> {
  final TransformationController _transform = TransformationController();
  Offset _doubleTapAt = Offset.zero;

  @override
  void initState() {
    super.initState();
    _transform.addListener(_reportZoom);
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  bool _wasZoomed = false;

  /// True while a one-finger drag is turning the page.
  bool _swiping = false;

  void _reportZoom() {
    final zoomed = _transform.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed != _wasZoomed) setState(() => _wasZoomed = zoomed);
  }

  // InteractiveViewer gets every finger, so a pinch always zooms. One
  // finger on a picture that is not zoomed in turns the page instead. If a
  // second finger lands during such a drag, the page springs back and the
  // pinch takes over.
  void _onInteractionUpdate(ScaleUpdateDetails details) {
    if (details.pointerCount > 1 || _wasZoomed) {
      _endSwipe(0);
      return;
    }
    _swiping = true;
    widget.onSwipe(details.focalPointDelta.dx);
  }

  void _endSwipe(double velocity) {
    if (!_swiping) return;
    _swiping = false;
    widget.onSwipeEnd(velocity);
  }

  void _toggleZoom() {
    if (_wasZoomed) {
      _transform.value = Matrix4.identity();
    } else {
      const scale = 2.5;
      final p = _doubleTapAt;
      _transform.value = Matrix4.identity()
        ..translateByDouble(-p.dx * (scale - 1), -p.dy * (scale - 1), 0, 1)
        ..scaleByDouble(scale, scale, 1, 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: widget.bytes,
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes == null) {
          return snapshot.connectionState == ConnectionState.done
              ? const Center(
                  child: Icon(
                    Icons.broken_image_outlined,
                    color: Colors.white54,
                    size: 48,
                  ),
                )
              : const SizedBox.expand();
        }
        return GestureDetector(
          onDoubleTapDown: (d) => _doubleTapAt = d.localPosition,
          onDoubleTap: _toggleZoom,
          child: InteractiveViewer(
            transformationController: _transform,
            maxScale: 6,
            onInteractionUpdate: _onInteractionUpdate,
            onInteractionEnd: (details) =>
                _endSwipe(details.velocity.pixelsPerSecond.dx),
            // Panning only matters when zoomed; otherwise a drag turns the
            // page.
            panEnabled: _wasZoomed,
            child: SizedBox.expand(
              child: Hero(
                tag: widget.heroTag,
                child: Image.memory(bytes, fit: BoxFit.contain),
              ),
            ),
          ),
        );
      },
    );
  }
}
