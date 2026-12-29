// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.

/// The notes shown in the README's screenshots, by file name, in the
/// note format described in the README.
const sampleNotes = <String, String>{
  'todo': '''
{"version": 1, "title": "To do", "pinned": "todo",
 "created": "2026-12-20T08:00:00.000Z", "updated": "2026-12-27T08:00:00.000Z",
 "blocks": [{"type": "checklist", "items": [
   {"text": "Call Ibu about Sunday lunch", "checked": false},
   {"text": "Pick up the batik shirt from the tailor", "checked": false},
   {"text": "Buy batteries for the bike light", "checked": false}
 ]}]}''',
  'wifi': '''
{"version": 1, "title": "Wifi password", "pinned": "top",
 "created": "2026-12-01T10:00:00.000Z", "updated": "2026-12-01T10:00:00.000Z",
 "blocks": [{"type": "text", "text": "Network: Rumah Kancil\\nPassword: kancil-cerdik-42"}]}''',
  'trip': '''
{"version": 1, "title": "Trip to Yogyakarta",
 "created": "2026-12-20T09:00:00.000Z", "updated": "2026-12-27T15:10:00.000Z",
 "blocks": [
   {"type": "text", "text": "Four days in January, mostly by train. Book the Borobudur sunrise tour early.",
    "styles": [{"style": "bold", "start": 48, "end": 70}]},
   {"type": "table", "header": true, "rows": [
     ["Day", "Plan", "Eat"],
     ["Fri", "Kraton", "Gudeg"],
     ["Sat", "Borobudur", "Bakmi Jawa"],
     ["Sun", "Prambanan", "Sate klathak"],
     ["Mon", "Train home", ""]
   ]},
   {"type": "checklist", "items": [
     {"text": "Train tickets", "checked": true},
     {"text": "Guesthouse", "checked": true},
     {"text": "Sunrise tour", "checked": false},
     {"text": "Rain jacket", "checked": false}
   ]},
   {"type": "text", "text": "Ask the guesthouse about a batik class."}
 ]}''',
  'klepon': '''
{"version": 1, "title": "Klepon",
 "created": "2026-12-18T17:00:00.000Z", "updated": "2026-12-26T18:30:00.000Z",
 "blocks": [
   {"type": "text", "text": "Sweet rice cakes filled with palm sugar.\\n• 250 g glutinous rice flour\\n• 100 g palm sugar, chopped\\n• Pandan juice\\n• Grated coconut"},
   {"type": "text", "text": "Boil until they float, then roll in the coconut."}
 ]}''',
  'books': '''
{"version": 1, "title": "Books to read",
 "created": "2026-12-10T20:00:00.000Z", "updated": "2026-12-24T21:00:00.000Z",
 "blocks": [{"type": "checklist", "items": [
   {"text": "This Earth of Mankind", "checked": true},
   {"text": "Beauty Is a Wound", "checked": false},
   {"text": "The Rainbow Troops", "checked": false},
   {"text": "Laut Bercerita", "checked": false}
 ]}]}''',
  'plants': '''
{"version": 1, "title": "Watering the plants",
 "created": "2026-12-05T08:00:00.000Z", "updated": "2026-12-22T08:00:00.000Z",
 "blocks": [{"type": "table", "header": true, "rows": [
   ["Plant", "How often"],
   ["Monstera", "Weekly"],
   ["Orchid", "Every 10 days"],
   ["Basil", "Every day"]
 ]}]}''',
  'ideas': '''
{"version": 1, "title": "Gift ideas",
 "created": "2026-12-03T12:00:00.000Z", "updated": "2026-12-19T12:00:00.000Z",
 "blocks": [{"type": "text", "text": "Batik scarf for Mbak Sari, a coffee grinder for Dimas, and a wayang puppet for the twins."}]}''',
};
