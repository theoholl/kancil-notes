// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:async';

import 'package:flutter/foundation.dart';

/// Reads the bytes of a picture by its file name in the note store.
typedef ImageLoader = Future<Uint8List?> Function(String file);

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
