# Kancil

Kancil is a free, open source note app for Android, named after the clever
mouse-deer of Indonesian folklore.

A note is a stack of separate blocks, and each note is saved as a readable
JSON file on your device.

<p>
  <img src="docs/screenshots/notes-list.png" width="240" alt="The list of notes">
  <img src="docs/screenshots/note.png" width="240" alt="A note with three text blocks">
  <img src="docs/screenshots/block-menu.png" width="240" alt="The menu of a block">
</p>

## What works today

- A list of notes, most recently changed first
- Opening a note shows its title and blocks
- Plain text blocks, edited with Flutter's standard text field
- Adding, deleting (with undo) and reordering blocks, by dragging the handle
  or with the block menu
- Automatic saving, one JSON file per note

Next on the plan: checklist blocks, bold and italic, bullet points, links,
galleries, tables, search and tags.

## Note format

Each note is a file named `<id>.json`:

```json
{
  "version": 1,
  "title": "Groceries & ideas",
  "created": "2026-12-20T09:00:00.000Z",
  "updated": "2026-12-20T15:10:00.000Z",
  "blocks": [
    { "type": "text", "text": "Things for the weekend." }
  ]
}
```

Block types and fields that this version does not understand are kept as
they are when a note is saved, so files written by a newer Kancil are not
damaged by an older one.

On Android, notes are stored in the app's own folder (`notes/` inside the app
documents folder). The web build keeps the same JSON in the browser's local
storage; it is meant for trying the app, not for keeping notes.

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
APK is signed with a debug key, so Android asks you to allow installing it.

## Code layout

```
lib/
  main.dart                  app entry point and theme
  models/                    Note and Block, and their JSON form
  storage/                   where notes are kept: files, browser, memory
  screens/                   notes list and note screen
  widgets/                   block tile and text block editor
test/                        model, file storage and app tests
```

## License

Kancil is licensed under the [GNU General Public License v3.0](LICENSE).
