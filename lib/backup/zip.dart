// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

/// A small reader and writer for zip files, enough for Kancil's backups.
///
/// Kancil writes every file uncompressed ("stored"): pictures are already
/// compressed, and notes are small. It reads stored files and, when given
/// an [Inflater], deflated ones, so a backup that someone unzipped and
/// zipped again with another tool still opens. Encrypted files and zip64
/// (files over 4 GB) are not supported.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

/// Something wrong with a zip file: not a zip, damaged, or using a feature
/// this reader doesn't support.
class ZipException implements Exception {
  const ZipException(this.message);

  final String message;

  @override
  String toString() => 'ZipException: $message';
}

/// Where a [ZipWriter] writes its bytes, in order.
abstract class ZipSink {
  Future<void> add(Uint8List bytes);
}

/// A zip file to read from, at any position.
abstract class ZipSource {
  Future<int> get length;

  /// [length] bytes from [offset]. Fewer only at the end of the file.
  Future<Uint8List> read(int offset, int length);
}

/// Unpacks raw deflate data (without a zlib header), which should come to
/// [size] bytes. Throws as soon as it would come to more, so that a small
/// file made to unpack to gigabytes never fills the memory.
typedef Inflater = Uint8List Function(Uint8List data, int size);

/// The largest file this reader unpacks from a zip. Far more than any
/// note or picture, and small enough to fit in a phone's memory.
const maxZipEntrySize = 256 << 20;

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

const _localSignature = 0x04034b50;
const _centralSignature = 0x02014b50;
const _endSignature = 0x06054b50;
const _localHeaderSize = 30;
const _centralHeaderSize = 46;
const _endSize = 22;

/// Bit 11 of the flags: the name is UTF-8.
const _utf8Flag = 0x0800;

/// Bit 0 of the flags: the file is encrypted.
const _encryptedFlag = 0x0001;

const _stored = 0;
const _deflated = 8;

/// The largest value a 32-bit field holds; zip64 uses it as a marker.
const _max32 = 0xFFFFFFFF;
const _max16 = 0xFFFF;

/// Writes a zip file, one file at a time, to a [ZipSink].
class ZipWriter {
  ZipWriter(this._sink);

  final ZipSink _sink;
  final _central = BytesBuilder(copy: false);
  final _names = <String>{};
  int _offset = 0;
  int _count = 0;
  bool _finished = false;

  /// Adds a file called [name] holding [data], stored uncompressed.
  Future<void> addFile(String name, Uint8List data, {DateTime? modified}) =>
      addRawFile(
        name,
        data,
        method: _stored,
        crc: crc32(data),
        size: data.length,
        modified: modified,
      );

  /// Adds a file whose data is already packed with [method]. Kancil only
  /// stores; this is here so that tests can make deflated files.
  @visibleForTesting
  Future<void> addRawFile(
    String name,
    Uint8List data, {
    required int method,
    required int crc,
    required int size,
    DateTime? modified,
  }) async {
    if (_finished) throw StateError('The zip file is finished');
    if (!_names.add(name)) throw ArgumentError('Two files named $name');
    final nameBytes = utf8.encode(name);
    if (nameBytes.length > _max16) throw ArgumentError('Name too long');
    if (_count + 1 >= _max16 ||
        data.length >= _max32 ||
        size >= _max32 ||
        _offset + _localHeaderSize + nameBytes.length + data.length >= _max32) {
      throw const ZipException('Too big for a zip file without zip64');
    }
    final (time, date) = _dosTime(modified ?? DateTime.now());

    final local = ByteData(_localHeaderSize)
      ..setUint32(0, _localSignature, Endian.little)
      ..setUint16(4, 20, Endian.little) // version needed: 2.0
      ..setUint16(6, _utf8Flag, Endian.little)
      ..setUint16(8, method, Endian.little)
      ..setUint16(10, time, Endian.little)
      ..setUint16(12, date, Endian.little)
      ..setUint32(14, crc, Endian.little)
      ..setUint32(18, data.length, Endian.little)
      ..setUint32(22, size, Endian.little)
      ..setUint16(26, nameBytes.length, Endian.little)
      ..setUint16(28, 0, Endian.little);

    final central = ByteData(_centralHeaderSize)
      ..setUint32(0, _centralSignature, Endian.little)
      // Made by: Unix (3), version 2.0, so that unzip keeps the
      // permissions below.
      ..setUint16(4, (3 << 8) | 20, Endian.little)
      ..setUint16(6, 20, Endian.little)
      ..setUint16(8, _utf8Flag, Endian.little)
      ..setUint16(10, method, Endian.little)
      ..setUint16(12, time, Endian.little)
      ..setUint16(14, date, Endian.little)
      ..setUint32(16, crc, Endian.little)
      ..setUint32(20, data.length, Endian.little)
      ..setUint32(24, size, Endian.little)
      ..setUint16(28, nameBytes.length, Endian.little)
      ..setUint16(30, 0, Endian.little) // extra field
      ..setUint16(32, 0, Endian.little) // comment
      ..setUint16(34, 0, Endian.little) // disk
      ..setUint16(36, 0, Endian.little) // internal attributes
      // A regular file, readable by everyone, writable by its owner.
      ..setUint32(38, 0x81A4 << 16, Endian.little)
      ..setUint32(42, _offset, Endian.little);
    _central
      ..add(central.buffer.asUint8List())
      ..add(nameBytes);

    await _sink.add(local.buffer.asUint8List());
    await _sink.add(Uint8List.fromList(nameBytes));
    await _sink.add(data);
    _offset += _localHeaderSize + nameBytes.length + data.length;
    _count++;
  }

  /// Writes the list of files that ends every zip. Nothing can be added
  /// after.
  Future<void> finish() async {
    if (_finished) return;
    _finished = true;
    final central = _central.toBytes();
    final end = ByteData(_endSize)
      ..setUint32(0, _endSignature, Endian.little)
      ..setUint16(4, 0, Endian.little)
      ..setUint16(6, 0, Endian.little)
      ..setUint16(8, _count, Endian.little)
      ..setUint16(10, _count, Endian.little)
      ..setUint32(12, central.length, Endian.little)
      ..setUint32(16, _offset, Endian.little)
      ..setUint16(20, 0, Endian.little);
    await _sink.add(central);
    await _sink.add(end.buffer.asUint8List());
  }
}

/// One file listed in a zip.
class ZipEntry {
  const ZipEntry._({
    required this.name,
    required this.method,
    required this.flags,
    required this.crc,
    required this.compressedSize,
    required this.size,
    required this.localOffset,
  });

  final String name;
  final int method;
  final int flags;
  final int crc;
  final int compressedSize;

  /// The size of the file once unpacked.
  final int size;
  final int localOffset;

  bool get isDirectory => name.endsWith('/');
}

/// Reads the list of files in a zip, and each file on request.
class ZipReader {
  ZipReader._(this._source, this.entries, this._inflate);

  final ZipSource _source;
  final Inflater? _inflate;

  /// Every file in the zip, by name. Folders are left out.
  final Map<String, ZipEntry> entries;

  /// Reads the list of files of the zip in [source].
  ///
  /// Throws a [ZipException] if it isn't a zip file Kancil can read.
  static Future<ZipReader> open(ZipSource source, {Inflater? inflate}) async {
    final length = await source.length;
    if (length < _endSize) throw const ZipException('Not a zip file');
    // The end record is last, followed only by a comment of up to 64 KB.
    final tailLength = _min(length, _endSize + _max16);
    final tail = await source.read(length - tailLength, tailLength);
    final tailData = ByteData.sublistView(tail);
    var at = -1;
    for (var i = tail.length - _endSize; i >= 0; i--) {
      if (tailData.getUint32(i, Endian.little) == _endSignature) {
        at = i;
        break;
      }
    }
    if (at < 0) throw const ZipException('Not a zip file');
    final count = tailData.getUint16(at + 10, Endian.little);
    final centralSize = tailData.getUint32(at + 12, Endian.little);
    final centralOffset = tailData.getUint32(at + 16, Endian.little);
    if (count == _max16 || centralSize == _max32 || centralOffset == _max32) {
      throw const ZipException('zip64 is not supported');
    }
    if (centralOffset + centralSize > length) {
      throw const ZipException('The zip file is cut short');
    }
    final central = await source.read(centralOffset, centralSize);
    final data = ByteData.sublistView(central);
    final entries = <String, ZipEntry>{};
    final all = <ZipEntry>[];
    var p = 0;
    for (var i = 0; i < count; i++) {
      if (p + _centralHeaderSize > central.length ||
          data.getUint32(p, Endian.little) != _centralSignature) {
        throw const ZipException('The list of files is damaged');
      }
      final nameLength = data.getUint16(p + 28, Endian.little);
      final extraLength = data.getUint16(p + 30, Endian.little);
      final commentLength = data.getUint16(p + 32, Endian.little);
      final end = p + _centralHeaderSize + nameLength;
      if (end + extraLength + commentLength > central.length) {
        throw const ZipException('The list of files is damaged');
      }
      final entry = ZipEntry._(
        name: utf8.decode(
          Uint8List.sublistView(central, p + _centralHeaderSize, end),
          allowMalformed: true,
        ),
        flags: data.getUint16(p + 8, Endian.little),
        method: data.getUint16(p + 10, Endian.little),
        crc: data.getUint32(p + 16, Endian.little),
        compressedSize: data.getUint32(p + 20, Endian.little),
        size: data.getUint32(p + 24, Endian.little),
        localOffset: data.getUint32(p + 42, Endian.little),
      );
      if (entry.compressedSize == _max32 ||
          entry.size == _max32 ||
          entry.localOffset == _max32) {
        throw const ZipException('zip64 is not supported');
      }
      if (!entry.isDirectory) entries[entry.name] = entry;
      all.add(entry);
      p = end + extraLength + commentLength;
    }
    // Files that share their bytes are how a small zip is made to unpack
    // to far more than its size. No zip tool writes them.
    all.sort((a, b) => a.localOffset.compareTo(b.localOffset));
    for (var i = 1; i < all.length; i++) {
      final before = all[i - 1];
      if (before.localOffset + _localHeaderSize + before.compressedSize >
          all[i].localOffset) {
        throw const ZipException('Files in the zip overlap');
      }
    }
    return ZipReader._(source, entries, inflate);
  }

  /// The unpacked bytes of [entry], checked against its checksum.
  ///
  /// Throws a [ZipException] if the file is damaged or packed in a way
  /// this reader doesn't support.
  Future<Uint8List> read(ZipEntry entry) async {
    if (entry.flags & _encryptedFlag != 0) {
      throw ZipException('${entry.name} is encrypted');
    }
    if (entry.size > maxZipEntrySize ||
        entry.compressedSize > maxZipEntrySize) {
      throw ZipException('${entry.name} is too big');
    }
    final header = await _source.read(entry.localOffset, _localHeaderSize);
    final h = ByteData.sublistView(header);
    if (header.length < _localHeaderSize ||
        h.getUint32(0, Endian.little) != _localSignature) {
      throw ZipException('${entry.name} is damaged');
    }
    final start =
        entry.localOffset +
        _localHeaderSize +
        h.getUint16(26, Endian.little) +
        h.getUint16(28, Endian.little);
    final packed = await _source.read(start, entry.compressedSize);
    if (packed.length != entry.compressedSize) {
      throw ZipException('${entry.name} is cut short');
    }
    final Uint8List data;
    switch (entry.method) {
      case _stored:
        data = packed;
      case _deflated:
        final inflate = _inflate;
        if (inflate == null) {
          throw ZipException('${entry.name} is compressed');
        }
        try {
          data = inflate(packed, entry.size);
        } catch (_) {
          throw ZipException('${entry.name} is damaged');
        }
      default:
        throw ZipException('${entry.name} uses an unknown compression');
    }
    if (data.length != entry.size || crc32(data) != entry.crc) {
      throw ZipException('${entry.name} is damaged');
    }
    return data;
  }
}

int _min(int a, int b) => a < b ? a : b;

/// The time and date fields of a zip file, in the old MS-DOS format, which
/// counts from 1980 in local time with two-second steps.
(int, int) _dosTime(DateTime t) {
  final local = t.toLocal();
  if (local.year < 1980) return (0, (1 << 5) | 1); // 1 Jan 1980
  final year = local.year > 2107 ? 2107 : local.year;
  final time = (local.hour << 11) | (local.minute << 5) | (local.second ~/ 2);
  final date = ((year - 1980) << 9) | (local.month << 5) | local.day;
  return (time, date);
}

final Uint32List _crcTable = () {
  final table = Uint32List(256);
  for (var n = 0; n < 256; n++) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
    }
    table[n] = c;
  }
  return table;
}();

/// The CRC-32 checksum that zip files use.
int crc32(Uint8List data) {
  var crc = 0xFFFFFFFF;
  for (var i = 0; i < data.length; i++) {
    crc = _crcTable[(crc ^ data[i]) & 0xFF] ^ (crc >> 8);
  }
  return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}
