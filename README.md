# Kancil

Kancil is a free, open source note app for Android, named after the clever
mouse-deer of Indonesian folklore.

A note is a stack of separate blocks, and each note is saved as a readable
JSON file on your device.

<p>
  <img src="docs/screenshots/notes-list.png" width="200" alt="The list of notes">
  <img src="docs/screenshots/pinned.png" width="200" alt="A pinned Wifi password note above the other notes, whose previews show checklist boxes, table rows and bullets">
  <img src="docs/screenshots/note.png" width="200" alt="A note with text blocks and a checklist">
  <img src="docs/screenshots/editing-block.png" width="200" alt="Editing a block, with its actions in the title bar">
  <img src="docs/screenshots/add-block.png" width="200" alt="Choosing a block type to add">
  <img src="docs/screenshots/formatting.png" width="200" alt="Bold and italic text, with the formatting bar">
  <img src="docs/screenshots/link.png" width="200" alt="The cursor in a link, with its address and a remove button in the bar">
  <img src="docs/screenshots/bullets.png" width="200" alt="A text block with a bullet list, and the bullet button lit in the formatting bar">
  <img src="docs/screenshots/image-block.png" width="200" alt="An image block with three thumbnails and +2, being edited">
  <img src="docs/screenshots/table.png" width="200" alt="A table being edited, with tabs on the row and column of the cell and dashed buttons to add a row or column">
  <img src="docs/screenshots/image-viewer.png" width="200" alt="The third of five pictures shown full screen">
  <img src="docs/screenshots/search.png" width="200" alt="Searching for palm sugar, with the words marked in three notes">
  <img src="docs/screenshots/quick-todo.png" width="200" alt="The To do card under the greeting, with three tasks and a line to add one">
  <img src="docs/screenshots/backup.png" width="200" alt="Back up and restore: what goes in the backup, a Save button, and a button to open a backup file">
</p>

## What works today

- A list of notes, most recently changed first, with Kancil, an origami
  mouse-deer, greeting you at the top (and filling the empty list). There
  is no title bar: the app's name and the search button sit at the top of
  the greeting. Each
  note is a rounded tile, and a note you change slides up to the top
- Previews that show what kind of note it is: a checklist shows its open
  tasks with empty boxes and how many are done ("1 of 3 done"), a table
  shows its rows apart with the header row in bold, and bullet lists keep
  their bullets. Each checklist or table starts a line of its own
- Pinned notes: long-press a note in the list and choose Pin to top to
  keep it at the top under "Pinned". Pinning doesn't change
  the note's edited date. It is saved as `"pinned": "top"` in the note's
  file
- Opening a note shows its title and blocks
- Text blocks, edited with Flutter's standard text field; a block can
  hold several paragraphs
- Bold and italic in text blocks. While you edit a text block, a bar with
  **B** and *I* sits above the keyboard: select text and tap one to style it,
  or tap one with nothing selected to style what you type next. Ctrl+B and
  Ctrl+I work on a hardware keyboard
- Links in text blocks. Select text and tap the link button in the same bar
  to give it a web address (a link already on the clipboard is filled in),
  or tap it with nothing selected to add new linked text. Pasting a web
  address over selected text links it too. With the cursor in a link, the
  bar shows its address, which opens it, and buttons to edit or remove it
- Bullet lists in text blocks. Type `- ` (or `* `) at the start of a line,
  or tap the bullet button in the formatting bar (Ctrl+Shift+8), to make
  the line a bullet; the button turns every selected line into bullets
  and back. Enter starts the next bullet, Enter on an empty bullet ends the
  list, and Backspace just after a bullet takes it away. A bullet is saved
  as a `•` at the start of the line, so the note file stays plain text.
  A bullet long enough to wrap continues at the left edge
- Checklist blocks: Enter adds an item (splitting the text at the cursor),
  Backspace on an empty item removes it, empty items go when you leave the
  checklist, ticked items are struck through, pressing and holding a
  checkbox drags its item to a new place, and while you edit the
  checklist, swiping an item aside deletes it (with undo)
- Image blocks: take a photo, or choose one or several pictures from the
  gallery. One picture shows at the full width of the note (tall pictures
  are capped in height). Two share the width as square halves; three or
  more show as a row of square thirds, and with more than three the third
  is dimmed and shows how many more there are (+2). Press and hold a
  picture to select its block. Each block can have a caption, added with
  the caption button in the title bar; there is no caption line under the
  pictures until one is written. Tap a picture to see it full
  screen, swipe between the block's pictures, and pinch or double tap to
  zoom (a pinch always zooms, even if a finger slides first). Buttons there
  add more pictures to the block and delete the one shown (with undo);
  deleting the only picture deletes the block. "Add pictures" is also in the
  title bar while you edit an image block. Pictures
  are scaled down to at most 2048 pixels on their longest side
- Table blocks: a grid of plain text cells, edited in place. The first row
  can be a header. Columns are as wide as their text, between 80 and 200
  pixels, and longer text wraps; a narrower table is widened to fill the
  note, and a table wider than the screen scrolls
  sideways, with a fade at the edge that has more. While you edit a cell,
  its row and column get a soft tint and a small tab on the table's edge.
  A tab opens a menu that adds a row above or below (or a column left or
  right), moves the row or column, or deletes it (with undo); the first
  row's menu also turns the heading row on or off. Dashed buttons below
  the table add a row or a column at the end. The keyboard's Next key
  moves to the next cell, and on the last cell adds a row
- The note reads as one white sheet over the batik, with an "Edited" line
  above the title. Blocks have no boxes; the block you edit gets a soft
  tint and its drag handle on the left
- Adding, deleting (with undo) and reordering blocks. At the end of a
  note, "Keep writing…" adds a text block and three small buttons add a
  checklist, pictures or a table. Press and hold just left of a block (its
  handle shows while you edit it) to drag it: it lifts after a short hold,
  with a light vibration and a soft glow. While you edit a block, the
  title bar shows add (a text, checklist, image or table block below), move
  up, move down, delete and done for that block. New blocks get the cursor right away
- Search across notes: the search button above the list finds notes by
  their titles, text, checklist items, picture captions and table cells.
  Case and accents don't matter, and every word you type has to be in the
  note. Notes with the words in their title come first, and the words are
  marked in each result. When nothing matches, Kancil sniffs around for it
  (standing still, nose down, with reduced motion)
- A quick to-do list on the home screen: the To do list inside the greeting
  holds tasks that don't need a note of their own. Type in "Add a task" and
  press Enter to add one (the field stays ready for the next, and the new
  task slides in). Tap a task to edit it: as in a note's checklist, Enter
  adds a task below and Backspace on an empty one removes it, long tasks
  wrap, and a task left blank goes. Press and hold a task's checkbox to
  drag it to a new place. A ticked task
  stays a moment, struck through, then fades away; tick it off again in that
  moment to keep it. Swipe a task aside to delete it. "Show done" lists the
  ticked tasks under the others, to untick one or clear them all (deleting
  and clearing both have undo). Tap the header to fold the card to
  one line, which it remembers. Search finds its tasks too
- Phones, tablets, landscape and split screen. On a screen wider than a
  phone, the notes list and the note's sheet keep to a readable width
  (720 dp) in the middle, with the batik on either side, and the New note
  button sits by the notes. Kancil doesn't lock its orientation, which
  Android 16 ignores on large screens anyway
- Automatic saving, one JSON file per note
- Back up and restore, from the ⋮ menu next to search (Android only). "Save
  a backup" puts every note, picture and the To do list in one
  `.kancil` file, saved wherever Android's own picker offers: a cloud
  drive, Downloads, a USB stick. "Open a backup file" adds the notes from
  one, to move to a new phone. Restoring never deletes anything: a note
  that is on both keeps the copy changed last, and the backup's To do
  tasks are added to the list on the phone

Next on the plan: bullet points and tags.

## App icon

The icon is drawn in `assets/icon/` as SVG: a round icon, a full-bleed
version for masked web icons, and the foreground and one-colour (themed icon)
layers of the Android adaptive icon. The PNGs under `android/` and `web/` are
rendered from those files.

Launchers cut the adaptive icon to their own shape and only promise to show
the middle 66 dp circle of its 108 dp layers, so the whole head, ears
included, has to stay inside that circle.

## Note format

Each note is a file named `<id>.json`:

```json
{
  "version": 1,
  "title": "Groceries & ideas",
  "created": "2026-12-20T09:00:00.000Z",
  "updated": "2026-12-20T15:10:00.000Z",
  "blocks": [
    { "type": "text", "text": "Things for the weekend.",
      "styles": [{ "style": "bold", "start": 0, "end": 6 }] },
    { "type": "checklist", "items": [
      { "text": "Milk", "checked": true },
      { "text": "Bread", "checked": false }
    ]},
    { "type": "image", "caption": "The shopping list on the fridge",
      "images": [
        { "file": "images/20261220-151000-mf2k3a.jpg",
          "width": 1536, "height": 2048 }
      ]},
    { "type": "table", "header": true, "rows": [
      ["Item", "Qty"],
      ["Milk", "1 l"]
    ]}
  ]
}
```

A text block keeps its text as plain text and lists bold and italic as
ranges beside it, so any program can still read the words. A link is a
range with the style `link` and a `url`. `start` and `end`
count UTF-16 code units (as Dart and JavaScript count string positions), and
`end` is not included. The field is left out when nothing is styled.

An image block lists its pictures in `images`. Each points to its picture
with `file`, a path relative to the notes folder; the picture itself is not
inside the note. `width` and `height` are the picture's size in pixels, so
its space can be kept while it loads. When you go back to the notes list, pictures that no note mentions any
more (after deleting an image block or a note) are removed.

A table lists its cells row by row in `rows`; every row has the same number
of cells. `header` is left out when the first row is not a header.

The quick to-do list on the home screen is an ordinary note, titled "To do",
whose first checklist holds the tasks. It has `"pinned": "todo"` at the top,
which keeps it out of the notes list (it is only edited on its card), and
`"folded": true` while its card is folded. A Kancil from before the to-do
list shows it as any other note.

Block types and fields that this version does not understand, in a block
or at the top of the note, are kept as they are when a note is saved, so
files written by a newer Kancil are not damaged by an older one. A note
whose `version` is newer than this Kancil knows is shown, but not saved.

On Android, notes are stored in the app's own folder (`notes/` inside the app
documents folder), with pictures in `notes/images/`. The web build keeps the
same JSON, and pictures as base64, in the browser's local storage; it is meant for trying the app, not for keeping notes.

## Backup format

A backup is a `.kancil` file: a plain zip (nothing compressed, since
pictures already are) holding the notes folder just as the phone keeps it,
plus a file that says what it is.

```text
kancil-backup.json                       {"format": "kancil-backup", "version": 1, ...}
notes/20261221-183005-mf2k3a.json        one file per note, as above
notes/images/20261221-183112-q7x2pd.jpg  the pictures they show
```

So a backup can be unzipped and read without Kancil. Kancil also restores a
backup that was unzipped and zipped again, even with compression or inside
a folder. A backup with a newer `version`, or with a note from a newer
Kancil, is refused with a request to update first, rather than restored
wrongly.

## Try it

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.50 or
newer.

```sh
flutter pub get
flutter test                 # run the tests
flutter run -d chrome        # run in a browser
flutter run                  # run on a connected phone or a running emulator
```

To start an Android emulator, create a virtual device in Android Studio's
Device Manager (or with `flutter emulators --create`), then run
`flutter emulators --launch <name>` before `flutter run`.

Every push and pull request runs the tests on GitHub Actions and builds an
APK and the web app. Download them from the run's **Artifacts** section. The
APK is signed with a throwaway key, so Android asks you to allow installing
it, and it cannot update a Kancil installed from a release.

The APK is built twice, on two machines and with Flutter in two places, in
the folder F-Droid builds in (`tool/build_android.sh`). The check fails if
the two differ, because F-Droid only ships our signed APK when its own build
matches it byte for byte.

## Releases

Releases are signed with Kancil's release key, the same key for F-Droid and
Google Play, so you can switch between them without losing your notes. The
key is kept in the secrets of the repository's `release` environment, which
only version tags can use.

To make a release:

1. Raise `version` in `pubspec.yaml`: the name, and the number after the `+`
   (Android's version code, which must go up every time)
2. Add `fastlane/metadata/android/en-US/changelogs/<version code>.txt`
3. Merge, then tag the commit, such as `git tag v0.1.0 && git push origin v0.1.0`
4. The Release workflow builds the signed APK (and, with the upload key, the
   app bundle for Google Play) and makes a draft GitHub Release. Publish it

Versions starting with `0.` are pre-releases for trying the app before the
store launch.

To sign a release build on your own computer, put the key's details in
`android/key.properties` (git ignores it), as described at the top of
`android/app/build.gradle.kts`.

## Code layout

```
lib/
  main.dart                  app entry point and theme
  models/                    Note and Block, and their JSON form
  storage/                   where notes are kept: files or the browser
  backup/                    backup files: the zip, writing and restoring,
                             and Android's file pickers (with MainActivity)
  editing/                   NoteEditor: block changes and saving;
                             QuickTodo: the home screen's to-do list
  search/                    finding notes by their words
  screens/                   notes list, note screen, back up and restore
  widgets/                   the home screen's To do card
  widgets/blocks/            one editor per block type, the block tile,
                             the formatting bar, and the
                             full-screen picture viewer
  widgets/reorder/           Flutter's reorderable list, with one fix
  mascot/                    Kancil, its animations and the batik
                             background
test/                        model, storage, editor and app tests
```

## License

Kancil is free software: you can redistribute it and/or modify it under the
terms of the [GNU General Public License](LICENSE), version 3 or (at your
option) any later version (`GPL-3.0-or-later`). Every source file says so in
its header.

Kancil comes with no warranty; see the license for details.

Kancil builds on Flutter and a few packages from the Flutter and Dart teams,
all under BSD-3-Clause, MIT or Apache-2.0 licenses, which the GPL allows. The
app lists them all under ⋮ > About Kancil > View licenses.
`lib/widgets/reorder/reorderable_list.dart` is a lightly changed copy of
Flutter's own file and stays under Flutter's BSD license, which sits next to
it as `LICENSE-flutter`.

Kancil collects no data; see the [privacy policy](PRIVACY.md).
