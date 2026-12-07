import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:garage_money/garage_money.dart' show todayStr;
import 'package:material_ui/material_ui.dart';

import 'firebase_web.dart';
import 'logos.dart';
import 'models.dart';
import 'plan.dart';
import 'screens/build_sheet.dart';
import 'screens/car_editor.dart';
import 'screens/cars.dart';
import 'screens/inventory.dart' show ItemPage;
import 'screens/cost_editor.dart';
import 'screens/jobs.dart';
import 'screens/maint.dart';
import 'screens/more.dart';
import 'screens/notebook.dart' show NoteEditor;
import 'screens/photos_tab.dart';
import 'screens/search.dart';
import 'screens/workshop.dart';
import 'store.dart';
import 'updater.dart';
import 'theme.dart';
import 'widgets.dart';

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
      StoreScope(store: store, child: const HomeTabs());
}

/// Bottom menu: Garage | Capture | Search | Settings. Only garage-wide
/// things live here; everything about one car lives inside that car.
/// Capture opens the quick-add sheet. A side rail on wide screens.
class HomeTabs extends StatefulWidget {
  const HomeTabs({super.key});
  @override
  State<HomeTabs> createState() => _HomeTabsState();
}

class _HomeTabsState extends State<HomeTabs> {
  int tab = 0; // 0 garage, 1 search, 2 settings

  static const _pages = [CarsPage(), SearchPage(), MorePage()];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) checkForUpdate(context);
    });
  }

  // Menu slots include Capture (slot 1), which is a sheet, not a page.
  int get _slot => tab == 0 ? 0 : tab + 1;

  void _select(int slot) {
    if (slot == 1) {
      _quickAdd(context);
      return;
    }
    setState(() => tab = slot == 0 ? 0 : slot - 1);
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 800;
    final body = IndexedStack(index: tab, children: _pages);
    const items = [
      (Icons.garage_outlined, Icons.garage, 'Garage'),
      (Icons.photo_camera_outlined, Icons.photo_camera, 'Capture'),
      (Icons.search, Icons.search, 'Search'),
      (Icons.settings_outlined, Icons.settings, 'Settings'),
    ];
    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _slot,
              onDestinationSelected: _select,
              labelType: NavigationRailLabelType.all,
              backgroundColor: const Color(0xFF121315),
              indicatorColor: Colors.transparent,
              destinations: [
                for (final (i, s, l) in items)
                  NavigationRailDestination(
                    icon: Icon(i),
                    selectedIcon: Icon(s, color: PL.red),
                    label: Text(l),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      );
    }
    return Scaffold(
      body: body,
      bottomNavigationBar: NavigationBarTheme(
        data: NavigationBarThemeData(
          backgroundColor: const Color(0xFF121315),
          indicatorColor: Colors.transparent,
          labelTextStyle: WidgetStateProperty.resolveWith(
            (s) => TextStyle(
              fontSize: 12,
              color: s.contains(WidgetState.selected) ? PL.red : PL.muted,
              fontWeight: s.contains(WidgetState.selected)
                  ? FontWeight.w600
                  : FontWeight.w400,
            ),
          ),
        ),
        child: NavigationBar(
          selectedIndex: _slot,
          onDestinationSelected: _select,
          destinations: [
            for (final (i, s, l) in items)
              NavigationDestination(
                icon: Icon(i, color: PL.muted),
                selectedIcon: Icon(s, color: PL.red),
                label: l,
              ),
          ],
        ),
      ),
    );
  }
}

/// The + menu: the things logged most often, from anywhere.
Future<void> _quickAdd(BuildContext context) async {
  final st = StoreScope.of(context);
  final pick = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (s) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (k, icon, label) in const [
            ('photo', Icons.add_a_photo_outlined, 'Take a photo of a car'),
            ('build', Icons.fact_check_outlined, 'Part on a car'),
            ('note', Icons.edit_note, 'Note, decision or question'),
            ('job', Icons.handyman_outlined, 'Job done'),
            ('maint', Icons.check_circle_outline, 'Maintenance done'),
            ('cost', Icons.receipt_long, 'Cost on a car'),
            ('gcost', Icons.warehouse_outlined, 'Garage running cost'),
            ('shelf', Icons.inventory_2_outlined, 'Item on the shelf'),
            ('part', Icons.settings_outlined, 'Spare part'),
            ('car', Icons.directions_car_outlined, 'Car'),
          ])
            ListTile(
              leading: Icon(icon),
              title: Text(label),
              onTap: () => Navigator.pop(s, k),
            ),
        ],
      ),
    ),
  );
  if (pick == null || !context.mounted) return;
  switch (pick) {
    case 'gcost':
      openPage(context, const GarageCostEditor());
    case 'shelf':
      openPage(context, const ShelfEditor());
    case 'part':
      openPage(context, const ItemPage());
    case 'car':
      openPage(context, const CarEditor());
    default:
      final car = await pickCar(context, st);
      if (car == null || !context.mounted) {
        if (context.mounted && car == null && st.cars.isEmpty) {
          snack(context, 'Add a car first.');
        }
        return;
      }
      switch (pick) {
        case 'cost':
          openPage(context, CostEditor(car: car));
        case 'job':
          openPage(context, JobEditor(car: car));
        case 'photo':
          await quickPhoto(context, car);
        case 'note':
          openPage(context, NoteEditor(car: car));
        case 'build':
          openPage(context, BuildItemPage(car: car));
        case 'maint':
          await _pickMaint(context, st, car);
      }
  }
}

/// Which maintenance item was done: the most urgent first.
Future<void> _pickMaint(BuildContext context, Store st, Car car) async {
  final today = todayStr();
  final dues = [
    for (final m in st.maintOf(car.id))
      dueOf(m, today, carKm: car.km, jobs: st.jobsOf(car.id)),
  ]..sort((a, b) => a.state.index.compareTo(b.state.index));
  if (dues.isEmpty) {
    openPage(context, MaintEditor(car: car));
    return;
  }
  final m = await showModalBottomSheet<Object>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (s) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      builder: (s, ctl) => ListView(
        controller: ctl,
        children: [
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text('Something not on the plan'),
            onTap: () => Navigator.pop(s, 'new'),
          ),
          for (final d in dues)
            ListTile(
              leading: Container(
                width: 4,
                height: 32,
                color: dueColor(d.state),
              ),
              minLeadingWidth: 4,
              title: Text(d.item.item),
              subtitle: Text(dueText(d), style: const TextStyle(fontSize: 12)),
              onTap: () => Navigator.pop(s, d.item),
            ),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  if (m == 'new') {
    openPage(context, MaintEditor(car: car));
  } else if (m is MaintItem) {
    await logDone(context, st, car, m);
  }
}
