// MK's Garage redesign prototype: a navigable mock-up with demonstration
// data only. It never initialises Firebase, so it cannot read or change the
// owner's records.
//
// Run:   flutter run -d chrome -t lib/prototype/main_prototype.dart
// Build: flutter build web -t lib/prototype/main_prototype.dart
//
// Deep links (web, after #): /  /search  /car/<id>  /car/<id>/<section>
// /subject/<id>  /add  /add/<car>  /add/<car>/<kind>  /nav
// Cars: porsche, mustang, mercedes. Sections: home, work, maintenance,
// investigations, knowledge, parts, photos, documents, finances.
import 'package:material_ui/material_ui.dart';

import '../logos.dart';
import '../theme.dart';
import 'demo_data.dart';
import 'garage_home.dart';
import 'nav_map.dart';
import 'quick_add.dart';
import 'search.dart';
import 'subject.dart';
import 'vehicle.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Logos.load();
  runApp(const PrototypeApp());
}

class PrototypeApp extends StatelessWidget {
  const PrototypeApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: "MK's Garage · redesign prototype",
    debugShowCheckedModeBanner: false,
    themeMode: ThemeMode.dark,
    theme: PL.theme(),
    darkTheme: PL.theme(),
    onGenerateInitialRoutes: (name) => [
      _route('/'),
      if (name != '/' && name.isNotEmpty) _route(name),
    ],
    onGenerateRoute: (s) => _route(s.name ?? '/'),
  );
}

MaterialPageRoute<void> _route(String name) => MaterialPageRoute(
  settings: RouteSettings(name: name),
  builder: (_) => pageFor(name),
);

/// The page for a prototype path.
Widget pageFor(String name) {
  final u = Uri.parse(name);
  final p = u.pathSegments;
  if (u.queryParameters['nav'] != null) {
    sectionPicker = u.queryParameters['nav'] == 'picker';
  }
  if (p.isEmpty) return const GarageHome();
  switch (p[0]) {
    case 'search':
      return const SearchPage();
    case 'nav':
      return const NavMapPage();
    case 'car':
      final v = vehicleById(p.length > 1 ? p[1] : 'porsche');
      final sec = p.length > 2 ? sectionOf(p[2]) : Section.home;
      return VehiclePage(vehicle: v, section: sec);
    case 'subject':
      final s = subjectById(p.length > 1 ? p[1] : '') ?? subjects.first;
      return SubjectPage(subject: s);
    case 'add':
      final car = p.length > 1 && p[1] != 'garage' ? vehicleById(p[1]) : null;
      if (p.length > 2) {
        return QuickAddForm(kind: addKindOf(p[2]), vehicle: car);
      }
      return QuickAddPage(vehicle: car);
  }
  return const GarageHome();
}

/// Opens a prototype path on top of the current page.
void go(BuildContext context, String path) =>
    Navigator.of(context).pushNamed(path);
