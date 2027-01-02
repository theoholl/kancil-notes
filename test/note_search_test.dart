// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

import 'package:flutter_test/flutter_test.dart';
import 'package:kancil/models/block.dart';
import 'package:kancil/models/note.dart';
import 'package:kancil/search/note_search.dart';

Note note(String title, List<Block> blocks) =>
    Note(id: title.isEmpty ? 'untitled' : title, title: title, blocks: blocks);

void main() {
  final shopping = note('Shopping', [
    ChecklistBlock(
      items: [
        ChecklistItem(text: 'Tempeh'),
        ChecklistItem(text: 'Palm sugar', checked: true),
      ],
    ),
  ]);
  final trip = note('Trip to Yogyakarta', [
    TextBlock(text: 'Train leaves at 7.\nVisit Prambanan at sunrise.'),
    TableBlock(
      rows: [
        ['Day', 'Plan'],
        ['Mon', 'Borobudur'],
      ],
    ),
  ]);
  final recipe = note('', [
    TextBlock(text: 'Gado-gado\nPeanut sauce with palm sugar.'),
    ImageBlock(
      images: [ImageItem(file: 'a.jpg')],
      caption: 'Crème brûlée',
    ),
  ]);
  final notes = [shopping, trip, recipe];

  List<String> titles(String query) => [
    for (final h in searchNotes(notes, query)) h.note.displayTitle,
  ];

  test('finds words in titles, text, checklists, tables and captions', () {
    expect(titles('yogya'), ['Trip to Yogyakarta']);
    expect(titles('prambanan'), ['Trip to Yogyakarta']);
    expect(titles('tempeh'), ['Shopping']);
    expect(titles('borobudur'), ['Trip to Yogyakarta']);
    expect(titles('brulee'), ['Gado-gado']);
  });

  test('ignores case and accents, both ways', () {
    expect(titles('TEMPEH'), ['Shopping']);
    expect(titles('crème'), ['Gado-gado']);
    expect(titles('creme'), ['Gado-gado']);
  });

  test('every word has to be in the note, anywhere in it', () {
    expect(titles('palm sugar'), ['Shopping', 'Gado-gado']);
    expect(titles('palm peanut'), ['Gado-gado']);
    expect(titles('palm borobudur'), isEmpty);
    expect(titles('trip mon'), ['Trip to Yogyakarta']);
  });

  test('an empty query finds nothing', () {
    expect(searchNotes(notes, '   '), isEmpty);
  });

  test('notes with the words in the title come first', () {
    final sugar = note('Sugar', [TextBlock(text: 'Brown')]);
    final hits = searchNotes([shopping, sugar], 'sugar');
    expect([for (final h in hits) h.note.title], ['Sugar', 'Shopping']);
  });

  test('marks the words in the title and the snippet', () {
    final hit = searchNotes(notes, 'sun').single;
    expect(hit.titleMatches, isEmpty);
    expect(hit.snippet, 'Visit Prambanan at sunrise.');
    expect(hit.snippetMatches, [(19, 22)]);

    final title = searchNotes(notes, 'trip').single;
    expect(title.titleMatches, [(0, 4)]);
    expect(title.snippet, isNull);
  });

  test('does not show the first line again when it is the title', () {
    final hit = searchNotes(notes, 'gado').single;
    expect(hit.titleMatches, [(0, 4), (5, 9)]);
    expect(hit.snippet, isNull);
  });

  test('marks words side by side as one', () {
    final hit = searchNotes([shopping], 'sugar palm').single;
    expect(hit.snippet, 'Palm sugar');
    expect(hit.snippetMatches, [(0, 10)]);
  });

  test('starts a long snippet near the words', () {
    final long = note('Long', [
      TextBlock(
        text:
            'This line goes on for quite a while before it gets to the '
            'mouse-deer that we are looking for.',
      ),
    ]);
    final hit = searchNotes([long], 'mouse').single;
    expect(hit.snippet, startsWith('…'));
    expect(hit.snippet, contains('mouse-deer'));
    final (start, end) = hit.snippetMatches.single;
    expect(hit.snippet!.substring(start, end), 'mouse');
  });

  test('does not match the "Untitled" placeholder', () {
    final picturesOnly = note('', [
      ImageBlock(images: [ImageItem(file: 'b.jpg')]),
    ]);
    final untitledTrip = note('Untitled trip', const []);
    expect(picturesOnly.displayTitle, 'Untitled');
    final found = searchNotes([picturesOnly, untitledTrip, recipe], 'untitled');
    expect(found.map((h) => h.note), [untitledTrip]);
    expect(searchNotes([picturesOnly], 'titled'), isEmpty);
  });

  test('folding keeps every character in place', () {
    const text = 'İstanbul Crème Ñandú';
    expect(foldForSearch(text).length, text.length);
    expect(foldForSearch('Crème Ñandú'), 'creme nandu');
  });
}
