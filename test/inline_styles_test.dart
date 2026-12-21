import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/models/block.dart';
import 'package:kancil/models/inline_styles.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/storage/note_store.dart';
import 'package:kancil/widgets/styled_text_controller.dart';
import 'package:material_ui/material_ui.dart';

const bold = InlineStyle.bold;
const italic = InlineStyle.italic;

void main() {
  group('Text block styles in JSON', () {
    test('round-trip as ranges beside the plain text', () {
      final note = Note(
        id: 'n1',
        blocks: [
          TextBlock(
            text: 'Buy milk today',
            styles: const [StyleRange(bold, 4, 8), StyleRange(italic, 9, 14)],
          ),
        ],
      );
      final json = jsonDecode(encodeNote(note)) as Map<String, dynamic>;
      expect(json['blocks'], [
        {
          'type': 'text',
          'text': 'Buy milk today',
          'styles': [
            {'style': 'bold', 'start': 4, 'end': 8},
            {'style': 'italic', 'start': 9, 'end': 14},
          ],
        },
      ]);
      final copy = decodeNote('n1', encodeNote(note))!;
      expect((copy.blocks.single as TextBlock).styles, const [
        StyleRange(bold, 4, 8),
        StyleRange(italic, 9, 14),
      ]);
    });

    test('plain text has no styles field', () {
      final json = TextBlock(text: 'Hi').toJson();
      expect(json.containsKey('styles'), isFalse);
    });

    test('drops broken ranges, clamps and merges the rest, keeps unknown '
        'styles', () {
      final block = Block.fromJson({
        'type': 'text',
        'text': 'Hello',
        'styles': [
          {'style': 'bold', 'start': 0, 'end': 2},
          {'style': 'bold', 'start': 1, 'end': 3},
          {'style': 'italic', 'start': 3, 'end': 99},
          {'style': 'underline', 'start': 0, 'end': 1},
          {'style': 'bold', 'start': 'x', 'end': 2},
          'nonsense',
        ],
      }) as TextBlock;
      expect(block.styles, const [
        StyleRange(bold, 0, 3),
        StyleRange('underline', 0, 1),
        StyleRange(italic, 3, 5),
      ]);
      expect(block.extra.containsKey('styles'), isFalse);
    });
  });

  group('Links in JSON', () {
    test('keep their address', () {
      final block = TextBlock(
        text: 'See Kancil',
        styles: const [StyleRange('link', 4, 10, url: 'https://kancil.app')],
      );
      final json = block.toJson();
      expect(json['styles'], [
        {'style': 'link', 'start': 4, 'end': 10, 'url': 'https://kancil.app'},
      ]);
      final copy = Block.fromJson(json) as TextBlock;
      expect(copy.styles, block.styles);
    });

    test('a link without an address is dropped', () {
      final block = Block.fromJson({
        'type': 'text',
        'text': 'abc',
        'styles': [
          {'style': 'link', 'start': 0, 'end': 3},
        ],
      }) as TextBlock;
      expect(block.styles, isEmpty);
    });

    test('two links side by side stay apart', () {
      final map = StyleMap.fromRanges(4, const [
        StyleRange('link', 0, 2, url: 'https://a.example'),
        StyleRange('link', 2, 4, url: 'https://b.example'),
      ]);
      expect(map.toRanges(), const [
        StyleRange('link', 0, 2, url: 'https://a.example'),
        StyleRange('link', 2, 4, url: 'https://b.example'),
      ]);
    });

    test('a block can hold many links', () {
      final ranges = [
        for (var i = 0; i < 100; i++)
          StyleRange('link', i, i + 1, url: 'https://example.com/$i'),
      ];
      expect(StyleMap.fromRanges(100, ranges).toRanges(), ranges);
    });
  });

  group('StyledTextController', () {
    StyledTextController make(
      String text, [
      List<StyleRange> styles = const [],
    ]) => StyledTextController(text: text, styles: styles);

    void select(StyledTextController c, int start, [int? end]) => c.selection =
        TextSelection(baseOffset: start, extentOffset: end ?? start);

    /// Types [s] at the cursor, the way the keyboard does.
    void type(StyledTextController c, String s) {
      final sel = c.selection;
      c.value = TextEditingValue(
        text: c.text.replaceRange(sel.start, sel.end, s),
        selection: TextSelection.collapsed(offset: sel.start + s.length),
      );
    }

    test('makes the selection bold, and plain again', () {
      final c = make('Buy milk today');
      select(c, 4, 8);
      expect(c.isActive(bold), isFalse);
      c.toggle(bold);
      expect(c.isActive(bold), isTrue);
      expect(c.styleRanges, const [StyleRange(bold, 4, 8)]);
      c.toggle(bold);
      expect(c.styleRanges, isEmpty);
    });

    test('a partly bold selection becomes all bold first', () {
      final c = make('abcdef', const [StyleRange(bold, 0, 2)]);
      select(c, 1, 4);
      expect(c.isActive(bold), isFalse);
      c.toggle(bold);
      expect(c.styleRanges, const [StyleRange(bold, 0, 4)]);
    });

    test('typed text takes the style of the text before it', () {
      final c = make('ab', const [StyleRange(italic, 0, 2)]);
      select(c, 2);
      type(c, 'cd');
      expect(c.styleRanges, const [StyleRange(italic, 0, 4)]);
      select(c, 0);
      type(c, 'X');
      expect(c.text, 'Xabcd');
      expect(c.styleRanges, const [StyleRange(italic, 0, 5)]);
    });

    test('styles move with text inserted or deleted before them', () {
      final c = make('one two', const [StyleRange(bold, 4, 7)]);
      select(c, 0);
      type(c, 'and ');
      expect(c.styleRanges, const [StyleRange(bold, 8, 11)]);
      c.value = const TextEditingValue(
        text: 'one two',
        selection: TextSelection.collapsed(offset: 0),
      );
      expect(c.styleRanges, const [StyleRange(bold, 4, 7)]);
    });

    test('toggling at the cursor styles what is typed next', () {
      final c = make('Hello ');
      select(c, 6);
      c.toggle(bold);
      expect(c.isActive(bold), isTrue);
      expect(c.styleRanges, isEmpty);
      type(c, 'world');
      expect(c.styleRanges, const [StyleRange(bold, 6, 11)]);
      // And off again for the next words.
      c.toggle(bold);
      type(c, '!');
      expect(c.styleRanges, const [StyleRange(bold, 6, 11)]);
    });

    test('moving the cursor forgets a toggle at the cursor', () {
      final c = make('Hello');
      select(c, 5);
      c.toggle(italic);
      select(c, 2);
      expect(c.isActive(italic), isFalse);
      type(c, 'x');
      expect(c.styleRanges, isEmpty);
    });

    const url = 'https://example.com';
    const linked = [StyleRange('link', 4, 8, url: url)];

    test('typing at the ends of a link does not grow it', () {
      final c = make('see this now', linked);
      select(c, 8);
      type(c, '!');
      select(c, 4);
      type(c, '>');
      expect(c.text, 'see >this! now');
      expect(c.styleRanges, const [StyleRange('link', 5, 9, url: url)]);
    });

    test('typing inside a link grows it', () {
      final c = make('see this now', linked);
      select(c, 6);
      type(c, 'xx');
      expect(c.styleRanges, const [StyleRange('link', 4, 10, url: url)]);
    });

    test('finds the link at the cursor, and removes it', () {
      final c = make('see this now', linked);
      select(c, 2);
      expect(c.link, isNull);
      select(c, 8);
      expect(c.link, (url: url, start: 4, end: 8));
      select(c, 5, 7);
      expect(c.link?.url, url);
      c.removeLink(4, 8);
      expect(c.styleRanges, isEmpty);
      expect(c.text, 'see this now');
    });

    test('links the selection, replacing an old link', () {
      final c = make('see this now', linked);
      c.setLink(0, 8, 'https://other.example');
      expect(c.styleRanges, const [
        StyleRange('link', 0, 8, url: 'https://other.example'),
      ]);
    });

    test('inserts linked text at the cursor', () {
      final c = make('Go to ');
      select(c, 6);
      c.insertLink('Kancil', url);
      expect(c.text, 'Go to Kancil');
      expect(c.styleRanges, const [StyleRange('link', 6, 12, url: url)]);
      type(c, '.');
      expect(c.styleRanges, const [StyleRange('link', 6, 12, url: url)]);
    });

    test('pasting a web address over selected text links it', () {
      final c = make('read the docs please');
      select(c, 9, 13);
      type(c, 'https://docs.example.com/start');
      expect(c.text, 'read the docs please');
      expect(c.styleRanges, const [
        StyleRange('link', 9, 13, url: 'https://docs.example.com/start'),
      ]);
      // Other text still replaces the selection.
      select(c, 0, 4);
      type(c, 'skim');
      expect(c.text, 'skim the docs please');
    });

    test('revision changes with text and styles, not with the cursor', () {
      final c = make('abc');
      final start = c.revision;
      select(c, 1);
      expect(c.revision, start);
      select(c, 0, 2);
      c.toggle(bold);
      expect(c.revision, start + 1);
      type(c, 'z');
      expect(c.revision, start + 2);
    });
  });
}
