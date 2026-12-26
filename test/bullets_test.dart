// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/models/block.dart';
import 'package:kancil/models/bullets.dart';
import 'package:kancil/models/inline_styles.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/widgets/blocks/styled_text_controller.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('Bullet lines', () {
    const text = 'Before\n• clean up\n\n• get feedback';

    test('are lines that start with the bullet', () {
      expect(bulletLineStarts(text).toList(), [7, 19]);
      expect(isBulletAt(text, 0), isFalse);
      expect(isBulletAt(text, 7), isTrue);
    });

    test('know their marker characters', () {
      expect(isInMarker(text, 7), isTrue);
      expect(isInMarker(text, 8), isTrue);
      expect(isInMarker(text, 9), isFalse);
      expect(isInMarker('a • b', 2), isFalse);
    });

    test('find the lines a selection touches', () {
      expect(lineStartsBetween(text, 2, 2), [0]);
      expect(lineStartsBetween(text, 2, 10), [0, 7]);
      // Ending at the very start of a line does not touch it.
      expect(lineStartsBetween(text, 2, 7), [0]);
      expect(lineStartsBetween(text, 0, text.length), [0, 7, 18, 19]);
    });

    test('are stored as plain text and kept as they are', () {
      final block = TextBlock.fromJson({'type': 'text', 'text': text});
      expect(block.text, text);
      expect(block.toJson(), {'type': 'text', 'text': text});
    });

    test('show without the bullet in previews and titles', () {
      final note = Note(
        id: 'n',
        blocks: [TextBlock(text: '• clean up\n• get feedback')],
      );
      expect(note.displayTitle, 'clean up');
      expect(note.preview, '• get feedback');
    });
  });

  group('StyledTextController bullets', () {
    StyledTextController make(String text, [int? cursor]) =>
        StyledTextController(text: text)
          ..selection = TextSelection.collapsed(offset: cursor ?? text.length);

    /// Types [s] at the cursor, the way the keyboard does.
    void type(StyledTextController c, String s) {
      final sel = c.selection;
      c.value = TextEditingValue(
        text: c.text.replaceRange(sel.start, sel.end, s),
        selection: TextSelection.collapsed(offset: sel.start + s.length),
      );
    }

    /// Deletes the character before the cursor, as Backspace does.
    void backspace(StyledTextController c) {
      final at = c.selection.baseOffset;
      c.value = TextEditingValue(
        text: c.text.replaceRange(at - 1, at, ''),
        selection: TextSelection.collapsed(offset: at - 1),
      );
    }

    int cursor(StyledTextController c) => c.selection.baseOffset;

    test('typing a dash and a space at the start of a line makes a bullet', () {
      final c = make('We need to\n');
      type(c, '-');
      type(c, ' ');
      expect(c.text, 'We need to\n• ');
      expect(cursor(c), c.text.length);
      type(c, 'clean up');
      expect(c.text, 'We need to\n• clean up');
    });

    test('a star works too, but a dash inside a line does not', () {
      final c = make('');
      type(c, '* a -');
      expect(c.text, '• a -');
      type(c, ' b');
      expect(c.text, '• a - b');
    });

    test('Enter on a bullet starts the next one', () {
      final c = make('• clean up');
      type(c, '\n');
      expect(c.text, '• clean up\n• ');
      expect(cursor(c), c.text.length);
    });

    test('Enter in the middle of a bullet moves the rest to a new one', () {
      final c = make('• clean up', 7);
      type(c, '\n');
      expect(c.text, '• clean\n•  up');
      expect(cursor(c), 10);
    });

    test('Enter on an empty bullet ends the list', () {
      final c = make('• clean up\n• ');
      type(c, '\n');
      expect(c.text, '• clean up\n');
      expect(cursor(c), c.text.length);
      type(c, 'Then');
      expect(c.text, '• clean up\nThen');
    });

    test('Enter on a plain line stays plain', () {
      final c = make('We need to');
      type(c, '\n');
      expect(c.text, 'We need to\n');
    });

    test('Backspace just after a bullet takes it away, keeping the text', () {
      final c = make('a\n• clean up', 4);
      backspace(c);
      expect(c.text, 'a\nclean up');
      expect(cursor(c), 2);
    });

    test('joining a bullet line to the line above drops its bullet', () {
      final c = make('a\n• b', 1);
      // Delete at the end of the line above.
      c.value = const TextEditingValue(
        text: 'a• b',
        selection: TextSelection.collapsed(offset: 1),
      );
      expect(c.text, 'ab');
      expect(cursor(c), 1);
    });

    test('the cursor never stops inside or just before a bullet', () {
      final c = make('a\n• b');
      c.selection = const TextSelection.collapsed(offset: 3);
      expect(cursor(c), 4);
      c.selection = const TextSelection.collapsed(offset: 2);
      expect(cursor(c), 4);
      // Moving left from just after the bullet goes to the line above.
      c.selection = const TextSelection.collapsed(offset: 3);
      expect(cursor(c), 1);
      // At the very start of the text, it stays after the bullet.
      final d = make('• b', 3);
      d.selection = const TextSelection.collapsed(offset: 2);
      d.selection = const TextSelection.collapsed(offset: 1);
      expect(cursor(d), 2);
    });

    test('pasted dash lines become bullets', () {
      final c = make('We need to\n');
      type(c, '- clean up\n- get feedback\nnot - this');
      expect(c.text, 'We need to\n• clean up\n• get feedback\nnot - this');
    });

    test('the bullet button turns lines into bullets and back', () {
      final c = make('We need to\n\nclean up\nget feedback');
      c.selection = const TextSelection(baseOffset: 12, extentOffset: 22);
      expect(c.isBulletLine, isFalse);
      c.toggleBullets();
      expect(c.text, 'We need to\n\n• clean up\n• get feedback');
      expect(
        c.selection,
        const TextSelection(baseOffset: 14, extentOffset: 26),
      );
      expect(c.isBulletLine, isTrue);
      c.toggleBullets();
      expect(c.text, 'We need to\n\nclean up\nget feedback');
      expect(
        c.selection,
        const TextSelection(baseOffset: 12, extentOffset: 22),
      );
    });

    test('the bullet button skips empty lines in a longer selection', () {
      final c = make('a\n\nb');
      c.selection = const TextSelection(baseOffset: 0, extentOffset: 4);
      c.toggleBullets();
      expect(c.text, '• a\n\n• b');
      // And back, though the empty line between has no bullet.
      c.selection = const TextSelection(baseOffset: 0, extentOffset: 8);
      c.toggleBullets();
      expect(c.text, 'a\n\nb');
    });

    test('the bullet button on an empty line starts a bullet there', () {
      final c = make('a\n');
      c.toggleBullets();
      expect(c.text, 'a\n• ');
      expect(cursor(c), 4);
    });

    test('a mixed selection becomes all bullets first', () {
      final c = make('• a\nb');
      c.selection = const TextSelection(baseOffset: 2, extentOffset: 5);
      c.toggleBullets();
      expect(c.text, '• a\n• b');
    });

    test('bullets are never bold, and bold still toggles off', () {
      final c = make('a\nb');
      c.selection = const TextSelection(baseOffset: 0, extentOffset: 3);
      c.toggleBullets();
      expect(c.text, '• a\n• b');
      c.selection = const TextSelection(baseOffset: 0, extentOffset: 7);
      c.toggle(InlineStyle.bold);
      expect(c.styleRanges, [
        const StyleRange('bold', 2, 4),
        const StyleRange('bold', 6, 7),
      ]);
      expect(c.isActive(InlineStyle.bold), isTrue);
      c.toggle(InlineStyle.bold);
      expect(c.styleRanges, isEmpty);
    });

    test('a new bullet after a bold line is not bold', () {
      final c = StyledTextController(
        text: '• a',
        styles: const [StyleRange('bold', 2, 3)],
      )..selection = const TextSelection.collapsed(offset: 3);
      type(c, '\n');
      expect(c.text, '• a\n• ');
      expect(c.styleRanges, [const StyleRange('bold', 2, 4)]);
    });

    testWidgets('the bullet is drawn muted', (tester) async {
      final c = make('• a');
      late TextSpan span;
      late Color muted;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              muted = Theme.of(context).colorScheme.onSurfaceVariant;
              span = c.buildTextSpan(context: context, withComposing: false);
              return const SizedBox();
            },
          ),
        ),
      );
      final marker = span.children!.first as TextSpan;
      expect(marker.text, '• ');
      expect(marker.style!.color, muted);
      final words = span.children![1] as TextSpan;
      expect(words.text, 'a');
      expect(words.style!.color, isNull);
    });
  });
}
