// Lets the owner pick a folder on the computer for a backup. Chrome and Edge
// on a computer can; other browsers and the phone app can't.
export 'backup_folder_stub.dart'
    if (dart.library.js_interop) 'backup_folder_web.dart';
