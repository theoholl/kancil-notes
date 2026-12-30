// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show Drag;
import 'package:flutter/services.dart'
    show HapticFeedback, LogicalKeyboardKey, SystemUiOverlayStyle;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/block.dart';
import '../system_bars.dart';
import '../undo_bar.dart';

/// Reads the bytes of a picture by its file name in the note store.
typedef ImageLoader = Future<Uint8List?> Function(String file);

/// A picture the user chose, before it is saved.
class PickedImage {
  const PickedImage({
    required this.bytes,
    required this.extension,
    this.width,
    this.height,
  });

  final Uint8List bytes;
  final String extension;
  final int? width;
  final int? height;
}

/// Where to take a new picture from.
enum ImageOrigin { camera, gallery }

/// Asks the user for pictures. Returns an empty list if they cancel.
typedef ImagePickerCallback = Future<List<PickedImage>> Function(
  ImageOrigin origin,
);

/// Pictures are made no larger than this on their longest side, which is
/// plenty for a phone screen and keeps notes small.
const maxImageSide = 2048.0;

/// Takes one photo with the camera, or picks any number of pictures with
/// the system's photo picker.
Future<List<PickedImage>> pickImagesWithSystem(ImageOrigin origin) async {
  final picker = ImagePicker();
  final files = switch (origin) {
    ImageOrigin.camera => [
      ?await picker.pickImage(
        source: ImageSource.camera,
        maxWidth: maxImageSide,
        maxHeight: maxImageSide,
        imageQuality: 85,
      ),
    ],
    ImageOrigin.gallery => await picker.pickMultiImage(
      maxWidth: maxImageSide,
      maxHeight: maxImageSide,
      imageQuality: 85,
    ),
  };
  return [for (final file in files) await _readPicked(file)];
}

Future<PickedImage> _readPicked(XFile file) async {
  final bytes = await file.readAsBytes();
  final name = file.name.toLowerCase();
  final dot = name.lastIndexOf('.');
  var extension = dot >= 0 ? name.substring(dot + 1) : 'jpg';
  if (extension == 'jpeg') extension = 'jpg';
  int? width, height;
  try {
    final image = await decodeImageFromList(bytes);
    width = image.width;
    height = image.height;
    image.dispose();
  } catch (_) {
    // Not a picture Flutter can read; it shows a placeholder instead.
  }
  return PickedImage(
    bytes: bytes,
    extension: extension,
    width: width,
    height: height,
  );
}

/// Asks whether to take a photo or choose one from the gallery.
Future<ImageOrigin?> showImageOriginSheet(BuildContext context) =>
    showModalBottomSheet<ImageOrigin>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const Key('image-from-camera'),
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, ImageOrigin.camera),
            ),
            ListTile(
              key: const Key('image-from-gallery'),
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              subtitle: const Text('Pick one or several'),
              onTap: () => Navigator.pop(context, ImageOrigin.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

/// Whether [focus] belongs to a text field.
bool _isEditingText(FocusNode? focus) =>
    focus?.context?.findAncestorWidgetOfExactType<EditableText>() != null;

/// Keeps the bytes of recently shown pictures, shared by every image block.
///
/// A block's widgets are built anew when it is dragged and dropped (and by
/// the drag's floating copy). Handing them the very same bytes lets Flutter
/// paint the already decoded picture in the first frame, instead of a
/// placeholder while the file is read again, which made pictures flicker.
class ImageBytesCache {
  ImageBytesCache._();

  /// Pictures are at most a few hundred KB, so this stays small.
  static const maxEntries = 60;

  /// Least recently used first.
  static final Map<String, Uint8List> _bytes = {};
  static final Map<String, Future<Uint8List?>> _pending = {};

  /// The bytes of [file] if they are already in memory.
  static Uint8List? peek(String file) {
    final bytes = _bytes.remove(file);
    if (bytes != null) _bytes[file] = bytes;
    return bytes;
  }

  /// The bytes of [file], read with [load] unless already in memory.
  static Future<Uint8List?> load(String file, ImageLoader load) {
    final bytes = peek(file);
    if (bytes != null) return SynchronousFuture(bytes);
    return _pending.putIfAbsent(file, () async {
      try {
        final loaded = await load(file);
        if (loaded != null) {
          _bytes[file] = loaded;
          while (_bytes.length > maxEntries) {
            _bytes.remove(_bytes.keys.first);
          }
        }
        return loaded;
      } finally {
        // The removed future is this very one; nothing waits on it here.
        // ignore: unawaited_futures
        _pending.remove(file);
      }
    });
  }

  /// Forgets everything. For tests.
  @visibleForTesting
  static void clear() {
    _bytes.clear();
    _pending.clear();
  }
}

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

  Widget _single(ThemeData theme, ImageItem item) {
    return FutureBuilder<Uint8List?>(
      future: _load(item.file),
      initialData: ImageBytesCache.peek(item.file),
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes == null && snapshot.connectionState != ConnectionState.done) {
          return _placeholder(theme, item, null);
        }
        if (bytes == null) {
          return _placeholder(theme, item, 'This picture is missing');
        }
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
    final picture = FutureBuilder<Uint8List?>(
      future: _load(item.file),
      initialData: ImageBytesCache.peek(item.file),
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes == null && snapshot.connectionState != ConnectionState.done) {
          return empty();
        }
        if (bytes == null) return empty(Icons.broken_image_outlined);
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
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Picture removed'),
        persist: keepUndoBar(context),
        showCloseIcon: keepUndoBar(context),
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            widget.block.images.insert(
              index.clamp(0, widget.block.images.length),
              item,
            );
            widget.onChanged();
            if (!mounted) return;
            setState(() => _index = index);
            _pages.jumpToPage(index);
          },
        ),
      ),
    );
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
