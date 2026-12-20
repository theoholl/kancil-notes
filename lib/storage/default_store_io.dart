import 'file_note_store.dart';
import 'note_store.dart';

Future<NoteStore> openStore() => FileNoteStore.inAppDocuments();
