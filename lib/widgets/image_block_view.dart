import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/block.dart';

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

/// Asks the user for a picture. Returns null if they cancel.
typedef ImagePickerCallback = Future<PickedImage?> Function(ImageOrigin origin);

/// Pictures are made no larger than this on their longest side, which is
/// plenty for a phone screen and keeps notes small.
const maxImageSide = 2048.0;

/// Picks a picture with the system's camera or photo picker.
Future<PickedImage?> pickImageWithSystem(ImageOrigin origin) async {
  final file = await ImagePicker().pickImage(
    source: origin == ImageOrigin.camera
        ? ImageSource.camera
        : ImageSource.gallery,
    maxWidth: maxImageSide,
    maxHeight: maxImageSide,
    imageQuality: 85,
  );
  if (file == null) return null;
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
              onTap: () => Navigator.pop(context, ImageOrigin.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

/// Shows an image block: the picture, and a caption field under it.
///
/// Tap the picture to see it full screen, where it can be zoomed. Tapping
/// the caption makes the block the one being edited, so that it can be
/// moved or deleted from the title bar.
class ImageBlockView extends StatefulWidget {
  const ImageBlockView({
    super.key,
    required this.block,
    required this.loadImage,
    required this.onChanged,
  });

  final ImageBlock block;
  final ImageLoader loadImage;
  final VoidCallback onChanged;

  /// Pictures are no taller than this in the note, so one tall photo does
  /// not fill the whole screen.
  static const maxHeight = 420.0;

  @override
  State<ImageBlockView> createState() => _ImageBlockViewState();
}

class _ImageBlockViewState extends State<ImageBlockView> {
  late final TextEditingController _caption = TextEditingController(
    text: widget.block.caption,
  );
  late Future<Uint8List?> _bytes = widget.loadImage(widget.block.file);

  @override
  void didUpdateWidget(ImageBlockView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.block.file != widget.block.file) {
      _bytes = widget.loadImage(widget.block.file);
    }
  }

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  void _openViewer(Uint8List bytes) {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black,
        pageBuilder: (context, animation, _) => FadeTransition(
          opacity: animation,
          child: ImageViewer(
            bytes: bytes,
            heroTag: widget.block.id,
            caption: widget.block.caption,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Lines the picture up with the text of text blocks.
        const SizedBox(height: 8),
        FutureBuilder<Uint8List?>(
          future: _bytes,
          builder: (context, snapshot) {
            final bytes = snapshot.data;
            if (snapshot.connectionState != ConnectionState.done) {
              return _placeholder(theme, null);
            }
            if (bytes == null) {
              return _placeholder(theme, 'This picture is missing');
            }
            return Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxHeight: ImageBlockView.maxHeight,
                ),
                child: Semantics(
                  image: true,
                  button: true,
                  label: widget.block.caption.isEmpty
                      ? 'Picture'
                      : widget.block.caption,
                  hint: 'Tap to view full screen',
                  child: GestureDetector(
                    key: const Key('image-block-picture'),
                    onTap: () => _openViewer(bytes),
                    child: Hero(
                      tag: widget.block.id,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(
                          bytes,
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                          errorBuilder: (context, _, _) => _placeholder(
                            theme,
                            'This picture can’t be shown',
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        TextField(
          key: const Key('image-caption'),
          controller: _caption,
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
        ),
      ],
    );
  }

  Widget _placeholder(ThemeData theme, String? message) {
    final ratio = widget.block.aspectRatio ?? 4 / 3;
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

/// A picture on a black screen, which can be pinched to zoom and dragged.
/// Double tap zooms in and back out.
class ImageViewer extends StatefulWidget {
  const ImageViewer({
    super.key,
    required this.bytes,
    required this.heroTag,
    this.caption = '',
  });

  final Uint8List bytes;
  final Object heroTag;
  final String caption;

  @override
  State<ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends State<ImageViewer> {
  final TransformationController _transform = TransformationController();
  Offset _doubleTapAt = Offset.zero;

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _toggleZoom() {
    if (_transform.value.getMaxScaleOnAxis() > 1.01) {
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
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onDoubleTapDown: (d) => _doubleTapAt = d.localPosition,
              onDoubleTap: _toggleZoom,
              child: InteractiveViewer(
                transformationController: _transform,
                maxScale: 6,
                child: Center(
                  child: Hero(
                    tag: widget.heroTag,
                    child: Image.memory(widget.bytes, fit: BoxFit.contain),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: IconButton(
                  key: const Key('close-image-viewer'),
                  tooltip: 'Close',
                  color: Colors.white,
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          ),
          if (widget.caption.trim().isNotEmpty)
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
                      widget.caption.trim(),
                      style: Theme.of(context).textTheme.bodyLarge
                          ?.copyWith(color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
