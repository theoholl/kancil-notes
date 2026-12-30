// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:kancil/models/block.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/screens/note_screen.dart';
import 'package:kancil/widgets/blocks/block_kind.dart';
import 'package:kancil/storage/file_note_store.dart';
import 'package:kancil/storage/note_store.dart';

import 'support/memory_note_store.dart';

import 'package:kancil/widgets/blocks/image_block_view.dart';
import 'package:kancil/widgets/blocks/image_bytes_cache.dart';
import 'package:kancil/widgets/blocks/image_picking.dart';
import 'package:kancil/widgets/blocks/image_viewer.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kancil/editing/note_editor.dart';

/// A 4 × 3 brown PNG.
final Uint8List tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAQAAAADCAIAAAA7ljmRAAAAEElEQVR4nGPojrOBIwacHAAPvA'
  '29HhxPpgAAAABJRU5ErkJggg==',
);

PickedImage get tinyPicked =>
    PickedImage(bytes: tinyPng, extension: 'png', width: 4, height: 3);

/// Picks one picture from the camera, or [galleryCount] from the gallery.
ImagePickerCallback fakePicker({int galleryCount = 1}) =>
    (origin) async => origin == ImageOrigin.camera
    ? [tinyPicked]
    : List.generate(galleryCount, (_) => tinyPicked);

ImageItem item(String file) => ImageItem(file: file, width: 4, height: 3);

/// An image block with [count] pictures saved in [store].
Future<ImageBlock> blockWithPictures(MemoryNoteStore store, int count) async =>
    ImageBlock(
      images: [
        for (var i = 0; i < count; i++)
          item(await store.saveImage(tinyPng, extension: 'png')),
      ],
    );

Future<void> waitForSave(WidgetTester tester) async {
  await tester.pump(NoteEditor.saveDelay + const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

List<Map<String, dynamic>> savedBlocks(MemoryNoteStore store, String id) => [
  for (final b in (jsonDecode(store.files[id]!) as Map)['blocks'] as List)
    Map<String, dynamic>.from(b as Map),
];

void main() {
  setUp(ImageBytesCache.clear);
  group('ImageBlock JSON', () {
    test('round-trips pictures, caption and sizes', () {
      final note = Note(
        id: 'n',
        blocks: [
          ImageBlock(
            images: [
              ImageItem(file: 'images/a.jpg', width: 800, height: 600),
              ImageItem(file: 'images/b.jpg'),
            ],
            caption: 'Whiteboard',
          ),
        ],
      );
      final json = jsonDecode(encodeNote(note)) as Map<String, dynamic>;
      expect(json['blocks'], [
        {
          'type': 'image',
          'images': [
            {'file': 'images/a.jpg', 'width': 800, 'height': 600},
            {'file': 'images/b.jpg'},
          ],
          'caption': 'Whiteboard',
        },
      ]);
      final copy = decodeNote('n', encodeNote(note))!.blocks.single;
      expect(copy, isA<ImageBlock>());
      copy as ImageBlock;
      expect(copy.images.map((i) => i.file), ['images/a.jpg', 'images/b.jpg']);
      expect(copy.caption, 'Whiteboard');
      expect(copy.images.first.aspectRatio, closeTo(4 / 3, 1e-9));
      expect(copy.images.last.aspectRatio, isNull);
    });

    test('reads the early form with one picture in the block', () {
      final block =
          decodeNote('n', '''
      { "blocks": [ { "type": "image", "file": "images/a.jpg",
        "caption": "Old", "width": 4, "height": 3 } ] }''')!.blocks.single
              as ImageBlock;
      expect(block.images.single.file, 'images/a.jpg');
      expect(block.images.single.width, 4);
      expect(block.caption, 'Old');
      expect(block.toJson(), {
        'type': 'image',
        'images': [
          {'file': 'images/a.jpg', 'width': 4, 'height': 3},
        ],
        'caption': 'Old',
      });
    });

    test('the last picture cannot be removed', () {
      final block = ImageBlock(
        images: [item('images/a.jpg'), item('images/b.jpg')],
      );
      expect(block.removeImage(0), isTrue);
      expect(block.removeImage(0), isFalse);
      expect(block.images.single.file, 'images/b.jpg');
    });

    test('keeps fields it does not know, and an image without a file', () {
      final note = decodeNote('n', '''
      { "blocks": [
        { "type": "image", "alt": "x",
          "images": [ { "file": "images/b.png", "rotate": 90 } ] },
        { "type": "image" },
        { "type": "image", "images": [] }
      ] }''')!;
      expect(note.blocks[0], isA<ImageBlock>());
      expect(note.blocks[1], isA<UnknownBlock>());
      expect(note.blocks[2], isA<UnknownBlock>());
      final again = jsonDecode(encodeNote(note)) as Map<String, dynamic>;
      expect(again['blocks'], [
        {
          'alt': 'x',
          'type': 'image',
          'images': [
            {'rotate': 90, 'file': 'images/b.png'},
          ],
        },
        {'type': 'image'},
        {'type': 'image', 'images': []},
      ]);
    });

    test('a note with only a picture is not blank; captions show in the '
        'preview', () {
      final note = Note(
        id: 'n',
        title: 'Trip',
        blocks: [
          ImageBlock(
            images: [item('images/a.jpg'), item('images/b.jpg')],
            caption: 'Bromo at dawn',
          ),
        ],
      );
      expect(note.isBlank, isFalse);
      expect(note.preview, 'Bromo at dawn');
      expect(note.imageFiles, ['images/a.jpg', 'images/b.jpg']);
    });
  });

  group('picture files', () {
    test('only names this app makes are accepted', () {
      expect(isImageFile(newImageFile('png')), isTrue);
      expect(newImageFile('../../x'), endsWith('.jpg'));
      expect(isImageFile('images/../secret.json'), isFalse);
      expect(isImageFile('/etc/passwd'), isFalse);
    });

    test('the memory store removes pictures no note mentions', () async {
      final store = MemoryNoteStore();
      final kept = await store.saveImage(tinyPng, extension: 'png');
      final dropped = await store.saveImage(tinyPng, extension: 'png');
      await store.save(
        Note(
          id: 'n',
          blocks: [
            ImageBlock(images: [item(kept)]),
          ],
        ),
      );
      await store.removeUnusedImages();
      expect(await store.loadImage(kept), tinyPng);
      expect(await store.loadImage(dropped), isNull);
    });

    test('the file store keeps pictures in an images folder', () async {
      final dir = await Directory.systemTemp.createTemp('kancil_img');
      addTearDown(() => dir.delete(recursive: true));
      final store = FileNoteStore(Directory('${dir.path}/notes'));
      final kept = await store.saveImage(tinyPng, extension: 'png');
      final dropped = await store.saveImage(tinyPng, extension: 'png');
      expect(File('${dir.path}/notes/$kept').existsSync(), isTrue);
      expect(await store.loadImage(kept), tinyPng);
      expect(await store.loadImage('../notes/$kept'), isNull);

      final damaged = await store.saveImage(tinyPng, extension: 'png');
      await store.save(
        Note(
          id: 'n',
          blocks: [
            ImageBlock(images: [item(kept)]),
          ],
        ),
      );
      // A damaged note that still names a picture keeps it.
      File('${dir.path}/notes/broken.json')
          .writeAsStringSync('{ "blocks": [ {"file": "$damaged"');
      await store.removeUnusedImages();
      expect(await store.loadImage(kept), tinyPng);
      expect(await store.loadImage(damaged), tinyPng);
      expect(await store.loadImage(dropped), isNull);
      // The pictures folder is not mistaken for a note.
      expect((await store.listNotes()).map((n) => n.id), ['n']);
    });
  });

  group('image blocks in a note', () {
    late MemoryNoteStore store;
    late Note note;

    setUp(() {
      store = MemoryNoteStore();
      note = Note(
        id: 'n1',
        title: 'Plan',
        blocks: [TextBlock(text: 'one')],
      );
    });

    Future<void> openNote(
      WidgetTester tester, {
      ImagePickerCallback? picker,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: NoteScreen(
            store: store,
            note: note,
            pickImage: picker ?? fakePicker(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> pickFrom(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    testWidgets('adds a picture from the button at the end', (tester) async {
      await openNote(tester);
      await tester.tap(find.byKey(const Key('add-image-block')));
      await tester.pumpAndSettle();
      expect(find.text('Take a photo'), findsOneWidget);
      await pickFrom(tester, 'image-from-camera');

      expect(find.byType(ImageBlockView), findsOneWidget);
      expect(store.images, hasLength(1));
      await waitForSave(tester);
      final blocks = savedBlocks(store, 'n1');
      expect(blocks.map((b) => b['type']), ['text', 'image']);
      expect(blocks[1]['images'], [
        {'file': store.images.keys.single, 'width': 4, 'height': 3},
      ]);
    });

    testWidgets('several pictures from the gallery make one block', (
      tester,
    ) async {
      await openNote(tester, picker: fakePicker(galleryCount: 5));
      await tester.tap(find.byKey(const Key('add-image-block')));
      await tester.pumpAndSettle();
      await pickFrom(tester, 'image-from-gallery');
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();

      expect(find.byType(ImageBlockView), findsOneWidget);
      // Three thumbnails, the last one saying how many more there are.
      expect(find.byKey(const Key('image-block-picture-2')), findsOneWidget);
      expect(find.byKey(const Key('image-block-picture-3')), findsNothing);
      expect(find.text('+2'), findsOneWidget);
      await waitForSave(tester);
      expect(savedBlocks(store, 'n1')[1]['images'], hasLength(5));
    });

    testWidgets('two or three pictures show without a count', (tester) async {
      note.blocks.add(await blockWithPictures(store, 3));
      await openNote(tester);
      expect(find.byKey(const Key('image-block-picture-2')), findsOneWidget);
      expect(find.byKey(const Key('more-pictures')), findsNothing);
      // Square thumbnails side by side.
      final first = tester.getRect(
        find.byKey(const Key('image-block-picture-0')),
      );
      final third = tester.getRect(
        find.byKey(const Key('image-block-picture-2')),
      );
      expect(first.width, closeTo(first.height, 0.01));
      expect(third.top, first.top);
      expect(third.left, greaterThan(first.right));
    });

    testWidgets('adds a picture below the edited block from the menu', (
      tester,
    ) async {
      note.blocks.add(TextBlock(text: 'two'));
      await openNote(tester);
      await tester.tap(find.text('one'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add block below'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PopupMenuItem<BlockKind>, 'Image'));
      await tester.pumpAndSettle();
      await pickFrom(tester, 'image-from-camera');
      await waitForSave(tester);
      expect(savedBlocks(store, 'n1').map((b) => b['type']), [
        'text',
        'image',
        'text',
      ]);
    });

    testWidgets('cancelling the picker adds nothing', (tester) async {
      await openNote(tester, picker: (_) async => const []);
      await tester.tap(find.byKey(const Key('add-image-block')));
      await tester.pumpAndSettle();
      await pickFrom(tester, 'image-from-gallery');
      expect(find.byType(ImageBlockView), findsNothing);
      expect(store.images, isEmpty);
    });

    testWidgets('holding a picture makes the block editable', (tester) async {
      note.blocks.add(await blockWithPictures(store, 1));
      await openNote(tester);
      expect(find.byTooltip('Add pictures'), findsNothing);
      await tester.longPress(find.byKey(const Key('image-block-picture-0')));
      await tester.pumpAndSettle();
      expect(find.byType(ImageViewer), findsNothing);
      expect(find.byTooltip('Delete block'), findsOneWidget);
      expect(find.byTooltip('Add pictures'), findsOneWidget);

      await tester.tap(find.byTooltip('Delete block'));
      await tester.pumpAndSettle();
      expect(find.byType(ImageBlockView), findsNothing);
    });

    testWidgets('a caption is added from the title bar and saved', (
      tester,
    ) async {
      note.blocks.add(await blockWithPictures(store, 1));
      await openNote(tester);
      // No caption line until one is asked for.
      expect(find.byKey(const Key('image-caption')), findsNothing);
      await tester.longPress(find.byKey(const Key('image-block-picture-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add caption'));
      await tester.pumpAndSettle();
      final field = find.byKey(const Key('image-caption'));
      expect(field, findsOneWidget);
      expect(
        tester.widget<TextField>(field).focusNode!.hasFocus,
        isTrue,
        reason: 'the cursor goes to the new caption',
      );
      await tester.enterText(field, 'Sunset');
      await waitForSave(tester);
      expect(savedBlocks(store, 'n1')[1]['caption'], 'Sunset');

      // A written caption stays once editing is done, and can be tapped.
      await tester.tap(find.byTooltip('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Sunset'), findsOneWidget);
      await tester.tap(find.text('Sunset'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Edit caption'), findsOneWidget);
    });

    testWidgets('an empty caption line goes away when editing ends', (
      tester,
    ) async {
      note.blocks.add(await blockWithPictures(store, 1));
      await openNote(tester);
      await tester.longPress(find.byKey(const Key('image-block-picture-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add caption'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('image-caption')), findsOneWidget);
      await tester.tap(find.byTooltip('Done'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('image-caption')), findsNothing);
    });

    testWidgets('two pictures share the width, half each', (tester) async {
      note.blocks.add(await blockWithPictures(store, 2));
      await openNote(tester);
      final first = tester.getRect(
        find.byKey(const Key('image-block-picture-0')),
      );
      final second = tester.getRect(
        find.byKey(const Key('image-block-picture-1')),
      );
      final row = tester.getRect(find.byType(ImageBlockView));
      expect(first.width, closeTo(first.height, 0.01));
      expect(second.top, first.top);
      expect(second.right, closeTo(row.right, 0.01));
      expect(first.width, closeTo((row.width - ImageBlockView.gap) / 2, 0.01));
    });

    testWidgets('while editing, the title bar adds more pictures', (
      tester,
    ) async {
      note.blocks.add(await blockWithPictures(store, 1));
      await openNote(tester, picker: fakePicker(galleryCount: 2));
      await tester.longPress(find.byKey(const Key('image-block-picture-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add pictures'));
      await tester.pumpAndSettle();
      await pickFrom(tester, 'image-from-gallery');
      expect(find.byKey(const Key('image-block-picture-2')), findsOneWidget);
      await waitForSave(tester);
      expect(savedBlocks(store, 'n1')[1]['images'], hasLength(3));
      expect(note.blocks, hasLength(2));
      // Only image blocks get the button.
      await tester.tap(find.text('one'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Delete block'), findsOneWidget);
      expect(find.byTooltip('Add pictures'), findsNothing);
    });

    testWidgets('tapping the picture opens it full screen', (tester) async {
      final block = await blockWithPictures(store, 1);
      block.caption = 'Sunset';
      note.blocks.add(block);
      await openNote(tester);
      await tester.tap(find.byKey(const Key('image-block-picture-0')));
      await tester.pumpAndSettle();
      expect(find.byType(ImageViewer), findsOneWidget);
      // One picture: no counter, but it can be deleted.
      expect(find.byKey(const Key('image-counter')), findsNothing);
      expect(find.byKey(const Key('remove-picture')), findsOneWidget);
      final viewer = find.byType(InteractiveViewer);
      expect(viewer, findsOneWidget);
      double scale() => tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!
          .value
          .getMaxScaleOnAxis();
      // Double tap zooms in, and again zooms back out.
      await tester.tap(viewer);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(viewer);
      await tester.pumpAndSettle();
      expect(scale(), greaterThan(2));
      await tester.tap(viewer);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(viewer);
      await tester.pumpAndSettle();
      expect(scale(), closeTo(1, 1e-9));
      await tester.tap(find.byKey(const Key('close-image-viewer')));
      await tester.pumpAndSettle();
      expect(find.byType(ImageViewer), findsNothing);
    });

    testWidgets('with reduced motion the viewer opens and closes at once', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      note.blocks.add(await blockWithPictures(store, 1));
      await openNote(tester);
      await tester.tap(find.byKey(const Key('image-block-picture-0')));
      await tester.pump();
      await tester.pump();
      // No fade and no flying picture: it's all there, and done.
      expect(find.byType(ImageViewer), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
      await tester.tap(find.byKey(const Key('close-image-viewer')));
      await tester.pump();
      await tester.pump();
      expect(find.byType(ImageViewer), findsNothing);
    });

    testWidgets('the +N thumbnail opens the viewer there; swipe through all', (
      tester,
    ) async {
      note.blocks.add(await blockWithPictures(store, 5));
      await openNote(tester);
      await tester.tap(find.byKey(const Key('image-block-picture-2')));
      await tester.pumpAndSettle();
      expect(find.text('3 / 5'), findsOneWidget);
      await tester.fling(
        find.byKey(const Key('image-pages')),
        const Offset(-400, 0),
        1000,
      );
      await tester.pumpAndSettle();
      expect(find.text('4 / 5'), findsOneWidget);
    });

    testWidgets('with a screen reader, buttons turn the pages', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      note.blocks.add(await blockWithPictures(store, 3));
      await openNote(tester);
      await tester.tap(find.byKey(const Key('image-block-picture-0')));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Picture 1 of 3'), findsWidgets);
      expect(
        tester
            .widget<IconButton>(
              find.descendant(
                of: find.byKey(const Key('previous-picture')),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byTooltip('Next picture'));
      await tester.pumpAndSettle();
      expect(find.text('2 / 3'), findsOneWidget);
      await tester.tap(find.byTooltip('Next picture'));
      await tester.pumpAndSettle();
      expect(find.text('3 / 3'), findsOneWidget);
      await tester.tap(find.byTooltip('Previous picture'));
      await tester.pumpAndSettle();
      expect(find.text('2 / 3'), findsOneWidget);
    });

    testWidgets('without a screen reader there are no page buttons', (
      tester,
    ) async {
      note.blocks.add(await blockWithPictures(store, 3));
      await openNote(tester);
      await tester.tap(find.byKey(const Key('image-block-picture-0')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('next-picture')), findsNothing);
    });

    testWidgets('the arrow keys turn the pages', (tester) async {
      note.blocks.add(await blockWithPictures(store, 3));
      await openNote(tester);
      await tester.tap(find.byKey(const Key('image-block-picture-1')));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(find.text('3 / 3'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(find.text('1 / 3'), findsOneWidget);
    });

    testWidgets('a screen reader scroll turns the page', (tester) async {
      final semantics = tester.ensureSemantics();
      note.blocks.add(await blockWithPictures(store, 3));
      await openNote(tester);
      await tester.tap(find.byKey(const Key('image-block-picture-0')));
      await tester.pumpAndSettle();
      tester.semantics.scrollLeft(
        scrollable: find.semantics.byLabel('Picture 1 of 3'),
      );
      await tester.pumpAndSettle();
      expect(find.text('2 / 3'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('removes one picture in the viewer, with undo', (tester) async {
      final block = await blockWithPictures(store, 3);
      final second = block.images[1].file;
      note.blocks.add(block);
      await openNote(tester);
      await tester.tap(find.byKey(const Key('image-block-picture-1')));
      await tester.pumpAndSettle();
      expect(find.text('2 / 3'), findsOneWidget);

      await tester.tap(find.byKey(const Key('remove-picture')));
      await tester.pumpAndSettle();
      expect(find.text('2 / 2'), findsOneWidget);
      expect(block.images.map((i) => i.file), isNot(contains(second)));

      await tester.tap(find.text('Undo').last);
      await tester.pumpAndSettle();
      expect(find.text('2 / 3'), findsOneWidget);
      expect(block.images[1].file, second);

      // Down to one picture.
      await tester.tap(find.byKey(const Key('remove-picture')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('remove-picture')));
      await tester.pumpAndSettle();
      expect(block.images, hasLength(1));
      expect(find.byKey(const Key('image-counter')), findsNothing);

      await tester.tap(find.byKey(const Key('close-image-viewer')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('image-block-picture-1')), findsNothing);
      await waitForSave(tester);
      expect(savedBlocks(store, 'n1')[1]['images'], hasLength(1));
    });

    testWidgets('deleting the only picture deletes the block, with undo', (
      tester,
    ) async {
      note.blocks.add(await blockWithPictures(store, 1));
      await openNote(tester);
      await tester.tap(find.byKey(const Key('image-block-picture-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('remove-picture')));
      await tester.pumpAndSettle();
      expect(find.byType(ImageViewer), findsNothing);
      expect(find.byType(ImageBlockView), findsNothing);
      expect(find.text('Picture deleted'), findsOneWidget);
      await waitForSave(tester);
      expect(savedBlocks(store, 'n1').map((b) => b['type']), ['text']);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.byType(ImageBlockView), findsOneWidget);
      await waitForSave(tester);
      expect(savedBlocks(store, 'n1').map((b) => b['type']), ['text', 'image']);
    });

    testWidgets('closing the viewer does not start editing the caption', (
      tester,
    ) async {
      note.blocks.add(await blockWithPictures(store, 2));
      await openNote(tester);
      // Edit the caption, then finish editing.
      await tester.longPress(find.byKey(const Key('image-block-picture-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add caption'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('image-caption')), 'Dawn');
      await tester.tap(find.byTooltip('Done'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('image-block-picture-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('close-image-viewer')));
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<EditableText>(),
        isNull,
      );
      expect(find.byTooltip('Delete block'), findsNothing);
    });

    testWidgets('pictures can be added from the viewer', (tester) async {
      note.blocks.add(await blockWithPictures(store, 5));
      await openNote(tester);
      await tester.tap(find.byKey(const Key('image-block-picture-2')));
      await tester.pumpAndSettle();
      expect(find.text('3 / 5'), findsOneWidget);
      await tester.tap(find.byKey(const Key('viewer-add-pictures')));
      await tester.pumpAndSettle();
      await pickFrom(tester, 'image-from-gallery');
      // The viewer stays open, on the new picture.
      expect(find.byType(ImageViewer), findsOneWidget);
      expect(find.text('6 / 6'), findsOneWidget);
      expect(
        tester
            .widget<PageView>(find.byKey(const Key('image-pages')))
            .controller!
            .page,
        5,
      );
      await tester.tap(find.byKey(const Key('close-image-viewer')));
      await tester.pumpAndSettle();
      expect(find.text('+3'), findsOneWidget);
      await waitForSave(tester);
      expect(savedBlocks(store, 'n1')[1]['images'], hasLength(6));
    });

    testWidgets('a pinch zooms instead of turning the page', (tester) async {
      note.blocks.add(await blockWithPictures(store, 3));
      await openNote(tester);
      await tester.tap(find.byKey(const Key('image-block-picture-0')));
      await tester.pumpAndSettle();
      final center = tester.getCenter(find.byType(ImageViewer));
      // Two fingers, the first one moving sideways before they spread.
      final a = await tester.startGesture(center - const Offset(20, 0));
      await tester.pump(const Duration(milliseconds: 16));
      await a.moveBy(const Offset(-30, 0));
      await tester.pump(const Duration(milliseconds: 16));
      final b = await tester.startGesture(center + const Offset(20, 0));
      for (var i = 0; i < 10; i++) {
        await a.moveBy(const Offset(-10, 0));
        await b.moveBy(const Offset(10, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await a.up();
      await b.up();
      await tester.pumpAndSettle();
      expect(find.text('1 / 3'), findsOneWidget);
      final viewer = find.byType(InteractiveViewer).first;
      expect(
        tester
            .widget<InteractiveViewer>(viewer)
            .transformationController!
            .value
            .getMaxScaleOnAxis(),
        greaterThan(1.5),
      );
    });

    testWidgets('a short slow drag springs back to the same picture', (
      tester,
    ) async {
      note.blocks.add(await blockWithPictures(store, 3));
      await openNote(tester);
      await tester.tap(find.byKey(const Key('image-block-picture-0')));
      await tester.pumpAndSettle();
      final center = tester.getCenter(find.byType(ImageViewer));
      final finger = await tester.startGesture(center);
      for (var i = 0; i < 10; i++) {
        await finger.moveBy(const Offset(-10, 0));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await finger.up();
      await tester.pumpAndSettle();
      expect(find.text('1 / 3'), findsOneWidget);
    });

    testWidgets('a rebuilt block shows its pictures in the first frame', (
      tester,
    ) async {
      // Dragging a block rebuilds it; reading the file again showed a
      // placeholder for a moment, which made the pictures flicker.
      final block = await blockWithPictures(store, 3);
      Widget view(Key key) => MaterialApp(
        home: Scaffold(
          body: ImageBlockView(
            key: key,
            block: block,
            loadImage: store.loadImage,
            onChanged: () {},
          ),
        ),
      );
      await tester.pumpWidget(view(const Key('a')));
      await tester.pumpAndSettle();
      await tester.pumpWidget(view(const Key('b')));
      expect(find.byType(Image), findsNWidgets(3));
    });

    testWidgets('closing the note takes its Undo bar away', (tester) async {
      note.blocks.add(await blockWithPictures(store, 3));
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => NoteScreen(store: store, note: note),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('image-block-picture-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('remove-picture')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('close-image-viewer')));
      await tester.pumpAndSettle();
      // Still there while the note is open.
      expect(find.text('Undo'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      // Undo now would change a note that is no longer being edited.
      expect(find.text('Undo'), findsNothing);
    });

    testWidgets('a missing picture says so', (tester) async {
      note.blocks.add(ImageBlock(images: [ImageItem(file: 'images/gone.jpg')]));
      await openNote(tester);
      expect(find.text('This picture is missing'), findsOneWidget);
    });
  });
}
