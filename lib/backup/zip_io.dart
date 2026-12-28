// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:io';
import 'dart:typed_data';

import 'zip.dart';

/// Writes a zip file straight to disk, so that a large backup never has to
/// fit in memory.
class FileZipSink implements ZipSink {
  FileZipSink(this._file);

  final RandomAccessFile _file;

  @override
  Future<void> add(Uint8List bytes) => _file.writeFrom(bytes);
}

/// Reads a zip file from disk, only the parts asked for.
class FileZipSource implements ZipSource {
  FileZipSource(this._file);

  final RandomAccessFile _file;

  /// Reads one part at a time: a [RandomAccessFile] has one position.
  Future<void> _last = Future.value();

  @override
  Future<int> get length => _file.length();

  @override
  Future<Uint8List> read(int offset, int length) {
    final done = _last.then((_) async {
      await _file.setPosition(offset);
      return _file.read(length);
    });
    _last = done.then((_) {}, onError: (_) {});
    return done;
  }
}

/// Unpacks deflated files, for backups zipped again with another tool.
Uint8List inflateRaw(Uint8List data) =>
    Uint8List.fromList(ZLibCodec(raw: true).decode(data));
