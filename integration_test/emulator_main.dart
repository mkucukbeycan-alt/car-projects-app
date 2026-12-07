// Test-only entry point (not part of the app). Runs the app's own Store
// code against a local Firestore/Auth emulator, never a real project, and
// prints one JSON line per scenario to the browser console.
// See docs/audits/integration-verification-plan.md (Track T).
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/widgets.dart';

import 'scenarios.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const opts = FirebaseOptions(
    apiKey: 'demo-key',
    appId: '1:1:web:1',
    messagingSenderId: '1',
    projectId: 'demo-garage', // demo- prefix: emulator only
    storageBucket: 'demo-garage.appspot.com',
  );
  // Two independent clients: separate apps, SDK instances and caches.
  final appA = await Firebase.initializeApp(options: opts);
  final appB = await Firebase.initializeApp(name: 'deviceB', options: opts);
  final dbA = FirebaseFirestore.instanceFor(app: appA);
  final dbB = FirebaseFirestore.instanceFor(app: appB);
  dbA.useFirestoreEmulator('127.0.0.1', 8080);
  dbB.useFirestoreEmulator('127.0.0.1', 8080);
  final authA = FirebaseAuth.instanceFor(app: appA);
  final authB = FirebaseAuth.instanceFor(app: appB);
  await authA.useAuthEmulator('127.0.0.1', 9099);
  await authB.useAuthEmulator('127.0.0.1', 9099);
  // Storage of device A (the default app), for the BA-V5 Storage check.
  await FirebaseStorage.instance.useStorageEmulator('127.0.0.1', 9199);
  final only = Uri.base.queryParameters['only'];
  final run = DateTime.now().millisecondsSinceEpoch;
  for (final s in scenarios) {
    if (only != null && !s.id.startsWith(only)) continue;
    // A fresh user per scenario, signed in on both devices.
    final mail = '${s.id.toLowerCase()}-$run@uat.test';
    final u = (await authA.createUserWithEmailAndPassword(
      email: mail,
      password: 'uat-only-123',
    )).user!;
    await authB.signInWithEmailAndPassword(
      email: mail,
      password: 'uat-only-123',
    );
    final sw = Stopwatch()..start();
    fails.clear();
    try {
      final notes = await s.run(Env(dbA, dbB, u.uid));
      _out({
        'id': s.id,
        'title': s.title,
        'pass': fails.isEmpty,
        if (fails.isNotEmpty) 'failed': [...fails],
        'notes': notes,
        'ms': sw.elapsedMilliseconds,
      });
    } catch (e, st) {
      _out({
        'id': s.id,
        'title': s.title,
        'pass': false,
        'error': '$e',
        if (fails.isNotEmpty) 'failed': [...fails],
        'stack': '$st'.split('\n').take(6).join(' | '),
        'ms': sw.elapsedMilliseconds,
      });
    }
  }
  _out({'done': true});
}

void _out(Map<String, Object?> m) =>
    // ignore: avoid_print
    print('EMU ${jsonEncode(m)}');
