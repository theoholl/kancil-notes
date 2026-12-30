// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/backup/zip.dart';
import 'package:kancil/backup/zip_io.dart';

import 'support/memory_zip.dart';

Future<Uint8List> zipOf(Map<String, List<int>> files) async {
  final sink = MemoryZipSink();
  final zip = ZipWriter(sink);
  for (final e in files.entries) {
    await zip.addFile(e.key, Uint8List.fromList(e.value));
  }
  await zip.finish();
  return sink.bytes;
}

Future<ZipReader> readerOf(Uint8List bytes) =>
    ZipReader.open(MemoryZipSource(bytes), inflate: inflateRaw);

void main() {
  test('crc32 matches the standard check value', () {
    expect(crc32(Uint8List.fromList(ascii.encode('123456789'))), 0xCBF43926);
    expect(crc32(Uint8List(0)), 0);
  });

  test('files come back exactly, names included', () async {
    final random = Random(7);
    final picture = List.generate(300000, (_) => random.nextInt(256));
    final bytes = await zipOf({
      'notes/a.json': utf8.encode('{"title": "Sate lilit"}'),
      'notes/images/x.jpg': picture,
      'notes/empty.json': [],
      'notes/ünïcödé ✓.json': utf8.encode('ok'),
    });
    final zip = await readerOf(bytes);
    expect(zip.entries.keys, [
      'notes/a.json',
      'notes/images/x.jpg',
      'notes/empty.json',
      'notes/ünïcödé ✓.json',
    ]);
    expect(
      utf8.decode(await zip.read(zip.entries['notes/a.json']!)),
      '{"title": "Sate lilit"}',
    );
    expect(await zip.read(zip.entries['notes/images/x.jpg']!), picture);
    expect(await zip.read(zip.entries['notes/empty.json']!), isEmpty);
    expect(
      utf8.decode(await zip.read(zip.entries['notes/ünïcödé ✓.json']!)),
      'ok',
    );
  });

  test('an empty zip has no files', () async {
    final zip = await readerOf(await zipOf({}));
    expect(zip.entries, isEmpty);
  });

  test('refuses two files with the same name', () async {
    final zip = ZipWriter(MemoryZipSink());
    await zip.addFile('a', Uint8List(1));
    expect(() => zip.addFile('a', Uint8List(1)), throwsArgumentError);
  });

  test('nothing can be added once finished', () async {
    final zip = ZipWriter(MemoryZipSink());
    await zip.finish();
    expect(() => zip.addFile('a', Uint8List(1)), throwsStateError);
  });

  test('anything that is not a zip is refused', () async {
    for (final bytes in [
      Uint8List(0),
      Uint8List.fromList(utf8.encode('{"notes": []}')),
      Uint8List.fromList(List.generate(5000, (i) => i * 31 % 256)),
    ]) {
      await expectLater(readerOf(bytes), throwsA(isA<ZipException>()));
    }
  });

  test('a cut-off zip is refused', () async {
    final bytes = await zipOf({'a.txt': List.filled(1000, 65)});
    await expectLater(
      readerOf(Uint8List.sublistView(bytes, 0, bytes.length - 30)),
      throwsA(isA<ZipException>()),
    );
  });

  test('a changed byte is caught by the checksum', () async {
    final bytes = await zipOf({'a.txt': List.filled(1000, 65)});
    // The data starts after the 30-byte header and the 5-byte name.
    bytes[30 + 5 + 500] = 66;
    final zip = await readerOf(bytes);
    await expectLater(
      zip.read(zip.entries['a.txt']!),
      throwsA(isA<ZipException>()),
    );
  });

  test('reads files that another tool deflated', () async {
    final text = utf8.encode('Kancil counts the crocodiles. ' * 200);
    final packed = Uint8List.fromList(ZLibCodec(raw: true).encode(text));
    expect(packed.length, lessThan(text.length));
    final sink = MemoryZipSink();
    final writer = ZipWriter(sink);
    await writer.addRawFile(
      'story.txt',
      packed,
      method: 8,
      crc: crc32(Uint8List.fromList(text)),
      size: text.length,
    );
    await writer.finish();

    final zip = await readerOf(sink.bytes);
    expect(await zip.read(zip.entries['story.txt']!), text);

    // Without an inflater, it says so instead of returning garbage.
    final plain = await ZipReader.open(MemoryZipSource(sink.bytes));
    await expectLater(
      plain.read(plain.entries['story.txt']!),
      throwsA(isA<ZipException>()),
    );
  });

  test('unknown compression is refused', () async {
    final sink = MemoryZipSink();
    final writer = ZipWriter(sink);
    await writer.addRawFile('x', Uint8List(4), method: 14, crc: 0, size: 4);
    await writer.finish();
    final zip = await readerOf(sink.bytes);
    await expectLater(
      zip.read(zip.entries['x']!),
      throwsA(isA<ZipException>()),
    );
  });

  test('encrypted files are refused', () async {
    final bytes = await zipOf({'secret.txt': utf8.encode('psst')});
    // Set bit 0 of the flags in the central directory entry.
    final data = ByteData.sublistView(bytes);
    for (var i = 0; i < bytes.length - 4; i++) {
      if (data.getUint32(i, Endian.little) == 0x02014b50) {
        data.setUint16(
          i + 8,
          data.getUint16(i + 8, Endian.little) | 1,
          Endian.little,
        );
      }
    }
    final zip = await readerOf(bytes);
    await expectLater(
      zip.read(zip.entries['secret.txt']!),
      throwsA(isA<ZipException>()),
    );
  });

  test('folders are left out of the list', () async {
    final zip = await readerOf(
      await zipOf({
        'notes/': [],
        'notes/a': [1],
      }),
    );
    expect(zip.entries.keys, ['notes/a']);
  });

  test('writes and reads through files on disk', () async {
    final dir = await Directory.systemTemp.createTemp('kancil_zip');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/test.kancil');
    final out = await file.open(mode: FileMode.write);
    final writer = ZipWriter(FileZipSink(out));
    final big = Uint8List.fromList(List.generate(2 << 20, (i) => i % 251));
    await writer.addFile('big.bin', big);
    await writer.addFile('small.txt', Uint8List.fromList(utf8.encode('hi')));
    await writer.finish();
    await out.close();

    final input = await file.open();
    addTearDown(input.close);
    final zip = await ZipReader.open(FileZipSource(input));
    // Read both at once: the reader keeps one position at a time.
    final both = await Future.wait([
      zip.read(zip.entries['big.bin']!),
      zip.read(zip.entries['small.txt']!),
    ]);
    expect(both[0], big);
    expect(utf8.decode(both[1]), 'hi');
  });

  test('the file opens with the standard unzip tool', () async {
    final unzip = await Process.run('which', ['unzip']);
    if (unzip.exitCode != 0) {
      markTestSkipped('unzip is not installed');
      return;
    }
    final dir = await Directory.systemTemp.createTemp('kancil_unzip');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/b.kancil')
      ..writeAsBytesSync(
        await zipOf({
          'notes/a.json': utf8.encode('{}'),
          'notes/images/p.jpg': [1, 2, 3],
        }),
      );
    final test = await Process.run('unzip', ['-t', file.path]);
    expect(test.exitCode, 0, reason: '${test.stdout}${test.stderr}');
  });

  group('a zip made to unpack to far more than its size', () {
    /// Changes field [at] of the [index]th entry in the list of files.
    Uint8List patchCentral(Uint8List bytes, int index, int at, int value) {
      final data = ByteData.sublistView(bytes);
      var p = data.getUint32(bytes.length - 22 + 16, Endian.little);
      for (var i = 0; i < index; i++) {
        p +=
            46 +
            data.getUint16(p + 28, Endian.little) +
            data.getUint16(p + 30, Endian.little) +
            data.getUint16(p + 32, Endian.little);
      }
      data.setUint32(p + at, value, Endian.little);
      return bytes;
    }

    test('unpacking stops past the size it says', () async {
      final text = Uint8List(10 << 20); // 10 MB of zeros packs to 10 KB.
      final packed = Uint8List.fromList(ZLibCodec(raw: true).encode(text));
      final sink = MemoryZipSink();
      final writer = ZipWriter(sink);
      await writer.addRawFile(
        'bomb.json',
        packed,
        method: 8,
        crc: crc32(text),
        size: 1000,
      );
      await writer.finish();
      final zip = await readerOf(sink.bytes);
      await expectLater(
        zip.read(zip.entries['bomb.json']!),
        throwsA(isA<ZipException>()),
      );
      expect(() => inflateRaw(packed, 1000), throwsA(isA<ZipException>()));
      expect(inflateRaw(packed, text.length), text);
    });

    test('a file bigger than any note or picture is refused', () async {
      final bytes = patchCentral(
        await zipOf({'a.json': utf8.encode('{}')}),
        0,
        24,
        maxZipEntrySize + 1,
      );
      final zip = await readerOf(bytes);
      await expectLater(
        zip.read(zip.entries['a.json']!),
        throwsA(isA<ZipException>()),
      );
    });

    test('files that share their bytes are refused', () async {
      final bytes = patchCentral(
        await zipOf({
          'a.json': utf8.encode('{"title": "A"}'),
          'b.json': utf8.encode('{"title": "B"}'),
        }),
        1,
        42,
        0, // b.json's bytes are a.json's.
      );
      await expectLater(readerOf(bytes), throwsA(isA<ZipException>()));
    });
  });
}
