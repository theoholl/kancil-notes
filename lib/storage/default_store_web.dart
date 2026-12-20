import 'local_storage_note_store.dart';
import 'note_store.dart';

Future<NoteStore> openStore() => LocalStorageNoteStore.open();
