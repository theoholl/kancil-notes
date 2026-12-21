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
        StyleRange(italic, 3, 5),
        StyleRange('underline', 0, 1),
      ]);
      expect(block.extra.containsKey('styles'), isFalse);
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
