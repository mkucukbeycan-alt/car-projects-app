// Automatic updates for the Android app: on start it asks GitHub for the
// newest release, and when its build number is higher than this app's it
// offers it. Update downloads the APK inside the app (kept, so a missed
// install never downloads again) and installs it through Android's
// installer session: after the first confirmed update, later ones install
// without Android's prompt (Android 12+). The data is in the cloud, so
// nothing is lost. The browser version is always the newest and is left alone.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

const _releases =
    'https://api.github.com/repos/mkucukbeycan-alt/car-projects-app/releases?per_page=10';

/// A release that can be installed: "0.9.1.50" and its APK link.
class AppRelease {
  final String name; // 0.9.1.50
  final int build; // 50
  final String apk;
  const AppRelease(this.name, this.build, this.apk);
}

/// The newest release with an APK in a GitHub releases list, or null.
AppRelease? newestRelease(List<dynamic> list) {
  AppRelease? best;
  for (final r in list.whereType<Map<String, dynamic>>()) {
    if (r['draft'] == true) continue;
    final tag = '${r['tag_name'] ?? ''}';
    final m = RegExp(r'^v(\d+\.\d+\.\d+)\.(\d+)$').firstMatch(tag);
    if (m == null) continue;
    final apk = [
      for (final a in (r['assets'] as List? ?? const []))
        if (a is Map && '${a['name']}'.endsWith('.apk'))
          '${a['browser_download_url']}',
    ].firstOrNull;
    if (apk == null) continue;
    final b = int.parse(m.group(2)!);
    if (best == null || b > best.build) {
      best = AppRelease('${m.group(1)}.${m.group(2)}', b, apk);
    }
  }
  return best;
}

/// This app's version, e.g. "0.9.1.50".
Future<String> appVersionText() async {
  final p = await PackageInfo.fromPlatform();
  return p.buildNumber.isEmpty ? p.version : '${p.version}.${p.buildNumber}';
}

/// Checks for a newer APK; offers it when there is one. With [quiet], says
/// nothing when the app is up to date or GitHub cannot be reached.
Future<void> checkForUpdate(BuildContext context, {bool quiet = true}) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  void say(String s) {
    if (!quiet && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
    }
  }

  try {
    final info = await PackageInfo.fromPlatform();
    final mine = int.tryParse(info.buildNumber) ?? 0;
    await _tidy(mine);
    final res = await http
        .get(
          Uri.parse(_releases),
          headers: {'Accept': 'application/vnd.github+json'},
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode == 404) {
      say(
        'Updates can\'t be checked while the app\'s GitHub repository is '
        'private.',
      );
      return;
    }
    if (res.statusCode != 200) {
      say('Could not check for updates (${res.statusCode}).');
      return;
    }
    final r = newestRelease(jsonDecode(res.body) as List);
    if (r == null || r.build <= mine) {
      say('You have the newest version.');
      return;
    }
    if (!context.mounted) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Update available'),
        content: Text(
          "MK's Garage ${r.name} is ready (you have "
          '${info.version}.${info.buildNumber}).\n\n'
          'Tap Update: it downloads here and installs. The first time, '
          'Android asks once to confirm; after that updates install on '
          'their own. Your data stays as it is.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Later'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Update'),
          ),
        ],
      ),
    );
    if (go == true && context.mounted) await _install(context, r);
  } catch (e) {
    say('Could not check for updates.');
  }
}

/// Where the APK of [name] is kept once fully downloaded.
String apkPath(String dir, String name) => '$dir/MKsGarage-$name.apk';

/// Old downloads to remove: kept APKs of builds at or below [mine], and
/// unfinished `.part` files of them.
List<String> staleApks(Iterable<String> files, int mine) => [
  for (final f in files)
    if (RegExp(r'MKsGarage-\d+\.\d+\.\d+\.(\d+)\.apk(\.part)?$').firstMatch(f)
        case final m? when int.parse(m.group(1)!) <= mine)
      f,
];

/// Removes downloads of this build or older, so the phone keeps none it
/// no longer needs.
Future<void> _tidy(int mine) async {
  try {
    final files = Directory.systemTemp.listSync().map((e) => e.path);
    for (final f in staleApks(files, mine)) {
      await File(f).delete();
    }
  } catch (_) {}
}

/// Downloads [r] with a progress bar (or reuses a finished download) and
/// installs it through Android's installer session; falls back to opening
/// the APK. When that fails, offers the download in the browser instead.
Future<void> _install(BuildContext context, AppRelease r) async {
  final progress = ValueNotifier<double>(0);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => AlertDialog(
      title: Text('Downloading ${r.name}'),
      content: ValueListenableBuilder<double>(
        valueListenable: progress,
        builder: (_, v, _) => LinearProgressIndicator(value: v > 0 ? v : null),
      ),
    ),
  );
  String? err;
  final client = http.Client();
  try {
    final f = File(apkPath(Directory.systemTemp.path, r.name));
    if (!await f.exists() || await f.length() == 0) {
      final res = await client.send(http.Request('GET', Uri.parse(r.apk)));
      if (res.statusCode != 200) throw 'Download failed (${res.statusCode}).';
      final total = res.contentLength ?? 0;
      final part = File('${f.path}.part');
      final sink = part.openWrite();
      var got = 0;
      await for (final chunk in res.stream) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) progress.value = got / total;
      }
      await sink.close();
      if (total > 0 && got != total) throw 'Download was cut off.';
      await part.rename(f.path);
    }
    progress.value = 1;
    try {
      await const MethodChannel('app.carprojects/installer')
          .invokeMethod<bool>('install', {'path': f.path});
    } on PlatformException catch (_) {
      final o = await OpenFilex.open(
        f.path,
        type: 'application/vnd.android.package-archive',
      );
      if (o.type != ResultType.done) {
        err =
            'Android did not open the installer (${o.message}). Allow '
            '"Install unknown apps" for MK\'s Garage in the phone settings '
            'and try again.';
      }
    }
  } catch (e) {
    err = '$e';
  } finally {
    client.close();
  }
  if (!context.mounted) return;
  Navigator.of(context, rootNavigator: true).pop();
  if (err != null) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 10),
        content: Text(err),
        action: SnackBarAction(
          label: 'BROWSER',
          onPressed: () =>
              launchUrl(Uri.parse(r.apk), mode: LaunchMode.externalApplication),
        ),
      ),
    );
  }
}
