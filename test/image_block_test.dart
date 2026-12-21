import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/models/block.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/screens/note_screen.dart';
import 'package:kancil/storage/file_note_store.dart';
import 'package:kancil/storage/note_store.dart';
import 'package:kancil/widgets/image_block_view.dart';
import 'package:material_ui/material_ui.dart';

/// A 4 × 3 brown PNG.
final Uint8List tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAQAAAADCAIAAAA7ljmRAAAAEElEQVR4nGPojrOBIwacHAAPvA'
  '29HhxPpgAAAABJRU5ErkJggg==',
);

Future<PickedImage?> fakePicker(ImageOrigin origin) async =>
    PickedImage(bytes: tinyPng, extension: 'png', width: 4, height: 3);

Future<void> waitForSave(WidgetTester tester) async {
  await tester.pump(NoteScreen.saveDelay + const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

List<Map<String, dynamic>> savedBlocks(MemoryNoteStore store, String id) => [
  for (final b in (jsonDecode(store.files[id]!) as Map)['blocks'] as List)
    Map<String, dynamic>.from(b as Map),
];

void main() {
  group('ImageBlock JSON', () {
    test('round-trips file, caption and size', () {
      final note = Note(
        id: 'n',
        blocks: [
          ImageBlock(
            file: 'images/a.jpg',
            caption: 'Whiteboard',
            width: 800,
            height: 600,
          ),
        ],
      );
      final json = jsonDecode(encodeNote(note)) as Map<String, dynamic>;
      expect(json['blocks'], [
        {
          'type': 'image',
          'file': 'images/a.jpg',
          'caption': 'Whiteboard',
          'width': 800,
          'height': 600,
        },
      ]);
      final copy = decodeNote('n', encodeNote(note))!.blocks.single;
      expect(copy, isA<ImageBlock>());
      copy as ImageBlock;
      expect(copy.file, 'images/a.jpg');
      expect(copy.caption, 'Whiteboard');
      expect(copy.aspectRatio, closeTo(4 / 3, 1e-9));
    });

    test('keeps fields it does not know, and an image without a file', () {
      final note = decodeNote('n', '''
      { "blocks": [
        { "type": "image", "file": "images/b.png", "alt": "x" },
        { "type": "image" }
      ] }''')!;
      expect(note.blocks[0], isA<ImageBlock>());
      expect(note.blocks[1], isA<UnknownBlock>());
      final again = jsonDecode(encodeNote(note)) as Map<String, dynamic>;
      expect(again['blocks'], [
        {'alt': 'x', 'type': 'image', 'file': 'images/b.png'},
        {'type': 'image'},
      ]);
    });

    test('a note with only a picture is not blank; captions show in the '
        'preview', () {
      final note = Note(
        id: 'n',
        title: 'Trip',
        blocks: [ImageBlock(file: 'images/a.jpg', caption: 'Bromo at dawn')],
      );
      expect(note.isBlank, isFalse);
      expect(note.preview, 'Bromo at dawn');
      expect(note.imageFiles, ['images/a.jpg']);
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
          blocks: [ImageBlock(file: kept)],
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
          blocks: [ImageBlock(file: kept)],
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

    Future<void> openNote(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: NoteScreen(store: store, note: note, pickImage: fakePicker),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('adds a picture from the button at the end', (tester) async {
      await openNote(tester);
      await tester.tap(find.byKey(const Key('add-image-block')));
      await tester.pumpAndSettle();
      expect(find.text('Take a photo'), findsOneWidget);
      await tester.tap(find.byKey(const Key('image-from-gallery')));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();

      expect(find.byType(ImageBlockView), findsOneWidget);
      expect(store.images, hasLength(1));
      await waitForSave(tester);
      final blocks = savedBlocks(store, 'n1');
      expect(blocks.map((b) => b['type']), ['text', 'image']);
      expect(blocks[1]['file'], store.images.keys.single);
      expect(blocks[1]['width'], 4);
      expect(blocks[1]['height'], 3);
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
      await tester.tap(find.byKey(const Key('image-from-camera')));
      await tester.pumpAndSettle();
      await waitForSave(tester);
      expect(savedBlocks(store, 'n1').map((b) => b['type']), [
        'text',
        'image',
        'text',
      ]);
    });

    testWidgets('cancelling the picker adds nothing', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: NoteScreen(
            store: store,
            note: note,
            pickImage: (_) async => null,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-image-block')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('image-from-gallery')));
      await tester.pumpAndSettle();
      expect(find.byType(ImageBlockView), findsNothing);
      expect(store.images, isEmpty);
    });

    testWidgets('the caption is saved and makes the block editable', (
      tester,
    ) async {
      final file = await store.saveImage(tinyPng, extension: 'png');
      note.blocks.add(ImageBlock(file: file, width: 4, height: 3));
      await openNote(tester);
      await tester.tap(find.byKey(const Key('image-caption')));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Delete block'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('image-caption')), 'Sunset');
      await waitForSave(tester);
      expect(savedBlocks(store, 'n1')[1]['caption'], 'Sunset');

      await tester.tap(find.byTooltip('Delete block'));
      await tester.pumpAndSettle();
      expect(find.byType(ImageBlockView), findsNothing);
    });

    testWidgets('tapping the picture opens it full screen', (tester) async {
      final file = await store.saveImage(tinyPng, extension: 'png');
      note.blocks.add(ImageBlock(file: file, caption: 'Sunset'));
      await openNote(tester);
      await tester.tap(find.byKey(const Key('image-block-picture')));
      await tester.pumpAndSettle();
      expect(find.byType(ImageViewer), findsOneWidget);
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

    testWidgets('a missing picture says so', (tester) async {
      note.blocks.add(ImageBlock(file: 'images/gone.jpg'));
      await openNote(tester);
      expect(find.text('This picture is missing'), findsOneWidget);
    });
  });
}
