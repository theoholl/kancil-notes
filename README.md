# Kancil

Kancil is a free, open source note app for Android, named after the clever
mouse-deer of Indonesian folklore. A note is a stack of blocks (text,
checklists, pictures and tables), and each note is saved as a readable JSON
file on your device.

<p>
  <img src="fastlane/metadata/android/en-US/images/phoneScreenshots/1.png" width="200" alt="The home screen: Kancil's greeting, a To do card with three tasks, a pinned Wifi password note and other notes whose previews show bullets, checklist boxes and table rows">
  <img src="fastlane/metadata/android/en-US/images/phoneScreenshots/2.png" width="200" alt="Editing a trip note: the cursor in a table cell, with tabs on its row and column, buttons to add a row or column, and a checklist below">
  <img src="fastlane/metadata/android/en-US/images/phoneScreenshots/3.png" width="200" alt="Searching for batik, with the word marked in two notes and a to-do task">
  <img src="fastlane/metadata/android/en-US/images/phoneScreenshots/4.png" width="200" alt="Back up and restore: what goes in the backup, a Save button, the last backup's date, and a button to open a backup file">
</p>

## Features

**Home screen.** Kancil, an origami mouse-deer, greets you above your notes,
newest change first, on a batik background (light and dark). Previews show
what a note holds: open checklist tasks and how many are done, table rows,
bullets. Long-press a note to pin it to the top or delete it. Deleting never
asks: Kancil carries the note away, and Undo brings it back.

**Quick to-do list.** A To do card in the greeting holds tasks that don't need
a note of their own. Add, edit, drag and swipe away tasks as in a checklist;
ticked tasks fade out after a moment, and "Show done" brings them back. The
card folds to one line.

**Blocks.** "Keep writing…" at the end of a note adds text, and small buttons
beside it add a checklist, pictures or a table. Press and hold left of a block
to drag it. While you edit a block, the title bar adds a block below, moves it
up or down, or deletes it (with undo).

- **Text**: bold, italic, links and bullet lists from a bar above the
  keyboard (or Ctrl+B, Ctrl+I, Ctrl+Shift+8). Typing `- ` starts a bullet,
  and pasting a web address over selected text links it.
- **Checklists**: Enter adds an item, Backspace on an empty one removes it,
  hold a checkbox to drag its item, swipe an item aside to delete it.
- **Pictures**: take a photo or pick several from the gallery, with an
  optional caption. Tap one to see it full screen, swipe between them and
  pinch to zoom. Pictures are scaled to at most 2048 pixels.
- **Tables**: plain text cells, edited in place, with an optional heading
  row. Tabs on the edited cell's row and column add, move or delete rows and
  columns. Wide tables scroll sideways.

**Search** finds notes and to-do tasks by any word in titles, text,
checklists, captions and table cells, ignoring case and accents, and marks
the words in each result.

**Sharing and backup** (Android). Share a note from its title bar as a
`.kancil` file that another Kancil opens as a new note. From the ⋮ menu on the
home screen, save every note, picture and the to-do list in one `.kancil`
backup, wherever Android's picker offers, and restore it on a new phone.
Restoring never deletes anything: a note on both sides keeps the copy changed
last.

Kancil works on phones, tablets, in landscape and in split screen; on wide
screens notes keep to a readable width in the middle. Notes save
automatically. Kancil collects no data; see the [privacy policy](PRIVACY.md).

## Note format

Each note is a file named `<id>.json`:

```json
{
  "version": 1,
  "title": "Groceries & ideas",
  "created": "2026-12-20T09:00:00.000Z",
  "updated": "2026-12-20T15:10:00.000Z",
  "pinned": "top",
  "blocks": [
    { "type": "text", "text": "Things for the weekend.\n• Market",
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

- **Text** stays plain text, so any program can read the words. Bold, italic
  and links (`"style": "link"` with a `url`) are ranges beside it, counted in
  UTF-16 code units with `end` not included. A bullet is a `•` at the start
  of a line.
- **Pictures** live in `images/` next to the notes; `file` is relative to
  the notes folder, and `width` and `height` keep their space while they
  load. Pictures that no note uses any more are removed.
- **Tables** list cells row by row; every row has the same length.
- **Optional fields** (`styles`, `caption`, `header`, `pinned`) are left out
  when unused.
- **The to-do list** is an ordinary note titled "To do" with
  `"pinned": "todo"`, which keeps it on its card and out of the list, and
  `"folded": true` while the card is folded.

Fields and block types this version doesn't know are kept when a note is
saved, so an older Kancil never damages a newer one's notes. A note with a
newer `version` is shown but not saved.

On Android, notes are kept in `notes/` in the app's documents folder. The web
build keeps them, with pictures as base64, in the browser's local storage; it
is for trying the app, not for keeping notes.

### Backup and shared note files

A `.kancil` file is a plain, uncompressed zip of the notes folder as the
phone keeps it, plus a file that says what it is:

```text
kancil-backup.json                       {"format": "kancil-backup", "version": 1, ...}
notes/20261221-183005-mf2k3a.json        one file per note, as above
notes/images/20261221-183112-q7x2pd.jpg  the pictures they show
```

A shared note is the same, holding one note and its pictures, with the format
`kancil-note`. So these files can be unzipped and read without Kancil, and
Kancil still opens them after they are zipped again, compressed or inside a
folder. A file from a newer Kancil is refused with a request to update.

## Building

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.50 or
newer (CI uses 3.50.4).

```sh
flutter pub get
flutter test                 # run the tests
flutter run -d chrome        # run in a browser
flutter run                  # run on a connected phone or emulator
```

Every push and pull request runs the tests on GitHub Actions and builds an
APK and the web app, which you can download from the run's **Artifacts**. That
APK is signed with a throwaway key, so it cannot update a released Kancil.

CI also builds the APK twice, on two machines with Flutter in different
places (`tool/build_android.sh`), and fails if the two differ: F-Droid only
ships our signed APK when its own build matches it byte for byte.

The screenshots above, which are also F-Droid's, come from the web app with
sample notes; see the top of `tool/screenshots/take.js` to take them again.

## Releases

Releases are signed with one release key for F-Droid and Google Play, so you
can switch between them without losing notes. The key lives in the
repository's `release` environment, which only version tags can use.

1. Raise `version` in `pubspec.yaml`: the name, and the version code after
   the `+`, which must always go up
2. Add `fastlane/metadata/android/en-US/changelogs/<version code>.txt`
3. Merge, then tag the commit: `git tag v0.1.0 && git push origin v0.1.0`
4. The Release workflow builds the signed APK and Play app bundle and makes a
   draft GitHub Release. Publish it

Versions starting with `0.` are pre-releases. Store texts and pictures are in
`fastlane/metadata/`, and drafts for Play Console's forms are in
[`docs/store/google-play.md`](docs/store/google-play.md). To sign a release
on your own computer, see the top of `android/app/build.gradle.kts`.

The app icon is drawn as SVG in `assets/icon/`, and the PNGs under `android/`
and `web/` are rendered from it. Keep the whole head inside the middle 66 dp
circle of the 108 dp adaptive icon, the only part every launcher shape shows.

## Code layout

```
lib/
  main.dart          app entry point and theme
  models/            notes, blocks, inline styles, bullets and previews
  storage/           where notes are kept: files or the browser
  editing/           NoteEditor (block changes and saving) and QuickTodo
  search/            finding notes by their words
  backup/            .kancil files: the zip, backup, restore, sharing and
                     Android's file pickers
  screens/           notes list, note screen, back up and restore, About
  widgets/           the To do card, previews, undo bar, system bars and
                     the readable width on wide screens
  widgets/blocks/    one editor per block type, the formatting bar and the
                     picture viewer
  widgets/reorder/   Flutter's reorderable list, with one fix
  mascot/            Kancil, its animations and the batik background
test/                tests for all of the above
```

## License

Kancil is free software under the [GNU General Public License](LICENSE),
version 3 or (at your option) any later version (`GPL-3.0-or-later`). It
comes with no warranty.

Every source file says its license in an SPDX header; pictures, store texts
and generated files are covered by [`REUSE.toml`](REUSE.toml), and CI checks
all of it with [`reuse lint`](https://reuse.software). The license texts are
in `LICENSES/`. `lib/widgets/reorder/reorderable_list.dart` is a lightly
changed copy of Flutter's file and stays under Flutter's BSD-3-Clause
license.

Flutter and the packages Kancil uses are under BSD-3-Clause, MIT or Apache-2.0
licenses; the app lists them under ⋮ > About Kancil > View licenses.
