// Settings > Full backup: everything, into a folder on the computer, and
// back into an empty garage (lib/backup.dart).
import 'package:material_ui/material_ui.dart';

import '../backup.dart';
import '../backup_files.dart';
import '../backup_folder.dart';
import '../format.dart';
import '../store.dart';
import '../theme.dart';
import '../updater.dart' show appVersionText;
import '../widgets.dart';

/// Tests replace these.
BackupFiles Function() backupFiles = FirebaseBackupFiles.new;
Future<BackupFolder?> Function({required bool write}) pickFolder =
    pickBackupFolder;
bool Function() canPickFolder = () => canPickBackupFolder;

class BackupPage extends StatefulWidget {
  const BackupPage({super.key});
  @override
  State<BackupPage> createState() => _BackupPageState();
}

String _files(int n) => '${nf(n)} ${n == 1 ? 'file' : 'files'}';

class _BackupPageState extends State<BackupPage> {
  bool busy = false, backing = false, stop = false;
  String words = '';
  double? part;
  String result = '', error = '';

  void _step(String w, double? p) {
    if (mounted) {
      setState(() {
        words = w;
        part = p;
      });
    }
  }

  Future<void> _run(Future<String?> Function() work) async {
    setState(() {
      busy = true;
      stop = false;
      words = result = error = '';
      part = null;
    });
    var said = '', bad = '';
    try {
      said = await work() ?? '';
    } on BackupStopped {
      said =
          'Stopped. This backup is not complete. Back up into the same folder '
          'again to finish it.';
    } catch (e) {
      bad = '$e';
    }
    if (!mounted) return;
    setState(() {
      busy = backing = false;
      result = said;
      error = bad;
    });
  }

  Future<void> _backup(Store st) => _run(() async {
    final chosen = await pickFolder(write: true);
    if (chosen == null) return null;
    final to = await backupPlace(chosen);
    if (mounted) setState(() => backing = true);
    final at = DateTime.now().toIso8601String().substring(0, 19);
    final r = await makeBackup(
      user: st.root,
      files: backupFiles(),
      to: to,
      at: at,
      appVersion: await appVersionText().catchError((_) => ''),
      step: _step,
      stopped: () => stop || !mounted,
    );
    if (r.failed.isEmpty) await st.setLastBackup(at);
    return '${r.failed.isEmpty ? 'Backup complete' : 'Backup not complete'}: ${nf(r.records)} records, ${nf(r.files)} files '
        '(${nf(r.copied)} new), in the folder "${to.name}".'
        '${r.failed.isEmpty ? '' : '\n\n${_files(r.failed.length)} could not '
                  'be saved, also after trying again. Back up into the same '
                  'folder again: only what is missing is added.\n'
                  '${r.failed.values.take(10).join('\n')}'}'
        '${r.lost.isEmpty ? '' : '\n\n${r.lost.length} photo or document '
                  '${r.lost.length == 1 ? 'file was' : 'files were'} already '
                  'missing from the app\'s storage, so the backup can\'t hold '
                  '${r.lost.length == 1 ? 'it' : 'them'}:\n'
                  '${r.lost.take(10).join('\n')}'}';
  });

  Future<void> _restore(Store st) => _run(() async {
    final user = st.root;
    // First: the browser opens its window only right after a tap.
    final chosen = await pickFolder(write: false);
    if (chosen == null) return null;
    _step('Looking at this garage…', null);
    if (!await garageIsEmpty(user)) {
      throw const BackupError(
        'This garage is not empty. A backup is only restored into an empty '
        'one, so nothing can be overwritten.',
      );
    }
    _step('Checking the backup…', null);
    final folder = await restorePlace(chosen);
    final b = await findBackup(folder);
    if (!mounted ||
        !await confirm(
          context,
          'Restore this backup?',
          '${b.passed.isEmpty ? '' : 'A newer backup in this folder is not '
                        'complete, so this is the last complete one.\n\n'}'
              'Made ${b.at.replaceFirst('T', ' ')}: ${b.cars} cars, '
              '${nf(b.records.length)} records and ${nf(b.files.length)} files. '
              'They go into the garage of the account signed in now.'
              '${b.unsaved.isEmpty ? '' : '\n\n${_files(b.unsaved.length)} '
                        'could not be saved when this backup was made, so '
                        '${b.unsaved.length == 1 ? 'it' : 'they'} will be '
                        'missing.'}',
          ok: 'Restore',
        )) {
      return null;
    }
    final (records, files) = await restoreBackup(
      b: b,
      folder: folder,
      user: user,
      files: backupFiles(),
      step: _step,
    );
    return 'Restored and checked: ${nf(records)} records and ${nf(files)} '
        'files.';
  });

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final can = canPickFolder();
    const soft = TextStyle(color: PL.muted, height: 1.4);
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Full backup')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Saves everything in a folder on your computer: every record '
              'with its costs, and every photo and document. The backup gets its '
              'own folder, "$backupFolderName", inside the one you choose. '
              'Choose the same one each time; only new files are added.',
              style: soft,
            ),
            const SizedBox(height: 12),
            Text(
              st.lastBackup.isEmpty
                  ? 'No full backup yet.'
                  : 'Last full backup: ${fmtD(st.lastBackup.substring(0, 10))}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            if (!can)
              const Text(
                'Open the app in Chrome or Edge on a computer to make or '
                'restore a backup. The phone can\'t.',
                style: TextStyle(color: PL.orange),
              )
            else
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  icon: const Icon(Icons.save_alt),
                  label: const Text('Choose a folder and back up'),
                  onPressed: busy ? null : () => _backup(st),
                ),
              ),
            if (busy) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(value: part),
              const SizedBox(height: 8),
              Text(words),
              const Text('Keep this page open.', style: soft),
              if (backing)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => setState(() => stop = true),
                    child: const Text('Stop'),
                  ),
                ),
            ],
            if (result.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: SelectableText(result),
              ),
            if (error.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: SelectableText(
                  error,
                  style: const TextStyle(color: PL.orange),
                ),
              ),
            if (can) ...[
              const SizedBox(height: 28),
              Text('RESTORE', style: PL.heading(18)),
              const SizedBox(height: 6),
              const Text(
                'Puts a backup into an empty garage, for example after '
                'signing in with another Google account. It never changes a '
                'garage that has records.',
                style: soft,
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton(
                  onPressed: busy ? null : () => _restore(st),
                  child: const Text('Restore from a folder'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
