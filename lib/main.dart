import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import 'firebase_web.dart';
import 'logos.dart';
import 'screens/cars.dart';
import 'screens/global_nav.dart';
import 'screens/more.dart';
import 'screens/search.dart';
import 'side_scroll.dart';
import 'store.dart';
import 'updater.dart';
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
      scrollBehavior: const AppScrollBehavior(),
      builder: appFrame,
      home: const AuthGate(),
    );
  }
}

/// Around every page, sheet and dialog. On a wide screen (PC browser) pages
/// keep to a readable width. On a phone that draws the app behind its own
/// buttons (Android edge to edge, e.g. Samsung's three-button bar), the
/// app stops above them, so no button or last line hides behind the
/// phone's bar (owner UAT 2026-12-10). With the keyboard up the padding is
/// nil and the keyboard is handled as before.
Widget appFrame(BuildContext context, Widget? child) => ColoredBox(
  color: PL.bg,
  child: SafeArea(
    top: false,
    left: false,
    right: false,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: child,
      ),
    ),
  ),
);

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
  void initState() {
    super.initState();
    // TCMB deposit rates, refreshed about weekly (lib/deposit.dart).
    store.refreshDeposit().ignore();
  }

  @override
  void dispose() {
    store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      StoreScope(store: store, child: const HomeTabs());
}

/// The home: Garage | Search | Add | Settings (global_nav.dart). Only
/// garage-wide things live here; everything about one car lives inside
/// that car's vehicle page. Add opens the quick-add sheet.
class HomeTabs extends StatefulWidget {
  const HomeTabs({super.key});
  @override
  State<HomeTabs> createState() => _HomeTabsState();
}

class _HomeTabsState extends State<HomeTabs> {
  static const _pages = [CarsPage(), SearchPage(), MorePage()];

  @override
  void initState() {
    super.initState();
    homeTab.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) checkForUpdate(context);
    });
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    homeTab.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= wideNav;
    final tab = homeTab.value;
    final body = IndexedStack(index: tab, children: _pages);
    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            GlobalRail(selected: slotOf(tab), onHome: true),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      );
    }
    return Scaffold(
      body: body,
      bottomNavigationBar: GlobalBar(selected: slotOf(tab), onHome: true),
    );
  }
}
