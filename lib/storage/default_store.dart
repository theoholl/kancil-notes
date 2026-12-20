import 'note_store.dart';
import 'default_store_web.dart'
    if (dart.library.io) 'default_store_io.dart'
    as platform;

/// Opens the store that fits the platform: files on Android, browser
/// storage on the web.
Future<NoteStore> openDefaultStore() => platform.openStore();
