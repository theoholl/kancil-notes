// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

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
