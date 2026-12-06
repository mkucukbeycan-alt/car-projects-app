import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import 'firebase_web.dart';
import 'logos.dart';
import 'screens/garage.dart';
import 'store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: kIsWeb ? webFirebaseOptions : null);
  await Logos.load();
  runApp(const CarProjectsApp());
}

class CarProjectsApp extends StatelessWidget {
  const CarProjectsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: "MK's Garage",
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      theme: PL.theme(),
      darkTheme: PL.theme(),
      // On a wide screen (PC browser) keep pages to a readable width.
      builder: (context, child) => ColoredBox(
        color: PL.bg,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: child,
          ),
        ),
      ),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final user = snap.data;
        if (user == null) return const SignInPage();
        return HomeShell(key: ValueKey(user.uid), uid: user.uid);
      },
    );
  }
}

class SignInPage extends StatefulWidget {
  const SignInPage({super.key});
  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  bool busy = false;
  String? err;

  Future<void> _signIn() async {
    setState(() {
      busy = true;
      err = null;
    });
    try {
      if (kIsWeb) {
        await FirebaseAuth.instance.signInWithPopup(GoogleAuthProvider());
      } else {
        await FirebaseAuth.instance.signInWithProvider(GoogleAuthProvider());
      }
    } catch (e) {
      setState(() => err = 'Sign-in failed: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const CheckeredStrip(),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CarArt(width: 310),
                      const SizedBox(height: 20),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: "MK'S ", style: PL.display(40)),
                            TextSpan(
                              text: 'GARAGE',
                              style: PL.display(40, color: PL.red),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      FilledButton.icon(
                        onPressed: busy ? null : _signIn,
                        icon: const Icon(Icons.login),
                        label: const Text('Sign in with Google'),
                      ),
                      if (err != null) ...[
                        const SizedBox(height: 16),
                        Text(
                          err!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  final String uid;
  const HomeShell({super.key, required this.uid});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final Store store = Store(widget.uid)..start();

  @override
  void dispose() {
    store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      StoreScope(store: store, child: const GaragePage());
}
