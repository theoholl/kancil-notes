// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:typed_data';

import 'package:kancil/backup/zip.dart';

/// Keeps a zip file in memory.
class MemoryZipSink implements ZipSink {
  final _builder = BytesBuilder(copy: false);

  Uint8List get bytes => _builder.toBytes();

  @override
  Future<void> add(Uint8List bytes) async => _builder.add(bytes);
}

/// Reads a zip file kept in memory.
class MemoryZipSource implements ZipSource {
  MemoryZipSource(this.bytes);

  final Uint8List bytes;

  @override
  Future<int> get length async => bytes.length;

  @override
  Future<Uint8List> read(int offset, int length) async {
    final start = offset.clamp(0, bytes.length);
    final end = (offset + length).clamp(start, bytes.length);
    return Uint8List.sublistView(bytes, start, end);
  }
}
