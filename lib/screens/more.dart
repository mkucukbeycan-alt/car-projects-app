// The More tab: import, exchange rates, sign out, about.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../store.dart';
import '../updater.dart';
import '../theme.dart';
import '../widgets.dart';
import 'backup.dart';
import 'data_checks.dart';
import 'import_page.dart';
import 'rates.dart';

class MorePage extends StatelessWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final user = FirebaseAuth.instance.currentUser;
    final last = st.rates.isEmpty ? null : st.rates.last;
    return Scaffold(
      appBar: AppBar(title: Text('SETTINGS', style: PL.display(26))),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.upload_file),
            title: const Text('Import Excel'),
            subtitle: const Text(
              'Costs, budget, maintenance plan, jobs and margin from a cost '
              'workbook',
            ),
            onTap: () => openPage(context, const ImportPage()),
          ),
          ListTile(
            leading: const Icon(Icons.currency_exchange),
            title: const Text('Exchange rates'),
            subtitle: Text(
              last == null
                  ? 'No rates yet'
                  : 'Latest ${fmtD(last.date)}'
                        '${st.ownRatesOn ? ' · the garage\'s own' : ' · old shared table'}',
            ),
            onTap: () => openPage(context, const RatesPage()),
          ),
          ListTile(
            leading: const Icon(Icons.save_alt),
            title: const Text('Full backup'),
            subtitle: Text(
              st.lastBackup.isEmpty
                  ? 'Every record, photo and document in a folder on your '
                        'computer'
                  : 'Last one ${fmtD(st.lastBackup.substring(0, 10))}',
            ),
            onTap: () => openPage(context, const BackupPage()),
          ),
          if (st.showAll)
            ListTile(
              leading: const Icon(Icons.fact_check_outlined),
              title: const Text('Data checks'),
              subtitle: const Text(
                'Broken links between records, Excel re-import protection',
              ),
              onTap: () => openPage(context, const DataChecksPage()),
            ),
          SwitchListTile(
            key: const ValueKey('show-all'),
            secondary: const Icon(Icons.tune),
            title: const Text('Show everything'),
            subtitle: const Text(
              'Off: the everyday screens only. On: every tool (build sheet, '
              'investigations, readiness, data checks…). Nothing is deleted '
              'either way.',
            ),
            value: st.showAll,
            onChanged: st.setShowAll,
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(user?.displayName ?? 'Signed in'),
            subtitle: Text(user?.email ?? ''),
            trailing: TextButton(
              onPressed: () async {
                if (await confirm(
                  context,
                  'Sign out?',
                  'Your data stays in the cloud.',
                  ok: 'Sign out',
                )) {
                  await FirebaseAuth.instance.signOut();
                }
              },
              child: const Text('Sign out'),
            ),
          ),
          FutureBuilder<String>(
            future: appVersionText(),
            builder: (context, v) => ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text("MK's Garage ${v.data ?? ''}"),
              subtitle: kIsWeb
                  ? const Text('The browser version is always the newest.')
                  : const Text('Tap to check for updates'),
              onTap: kIsWeb
                  ? null
                  : () => checkForUpdate(context, quiet: false),
            ),
          ),
        ],
      ),
    );
  }
}
