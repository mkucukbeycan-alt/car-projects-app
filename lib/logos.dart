// Brand logos bundled with the app (assets/logos, see NOTICE.md there).
// A car shows the logo picked for it, or else the one matching its make.
import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

class Brand {
  final String name;
  final String slug;
  const Brand(this.name, this.slug);
  String get asset => 'assets/logos/$slug.png';
}

String _key(String s) => s
    .toLowerCase()
    .replaceAll('ö', 'o')
    .replaceAll('ü', 'u')
    .replaceAll('ş', 's')
    .replaceAll('ç', 'c')
    .replaceAll('ğ', 'g')
    .replaceAll('ı', 'i')
    .replaceAll('é', 'e')
    .replaceAll('ë', 'e')
    .replaceAll(RegExp(r'[^a-z0-9]'), '');

/// Common ways a make is written that differ from the logo's name.
const _alias = {
  'mercedes': 'mercedesbenz',
  'benz': 'mercedesbenz',
  'vw': 'volkswagen',
  'chevy': 'chevrolet',
  'alfa': 'alfaromeo',
  'landrover': 'landrover',
  'rangerover': 'landrover',
  'mini': 'mini',
};

class Logos {
  static List<Brand> all = const [];
  static final _byKey = <String, Brand>{};

  static Future<void> load() async {
    if (all.isNotEmpty) return;
    final raw = jsonDecode(
      await rootBundle.loadString('assets/logos/brands.json'),
    ) as List;
    all = [
      for (final m in raw)
        if (m is Map) Brand('${m['n']}', '${m['s']}'),
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    setBrands(all);
  }

  /// Used by tests, and by [load].
  static void setBrands(List<Brand> list) {
    all = list;
    _byKey.clear();
    for (final b in list) {
      _byKey[_key(b.name)] = b;
      _byKey[_key(b.slug)] = b;
    }
  }

  static Brand? bySlug(String slug) {
    for (final b in all) {
      if (b.slug == slug) return b;
    }
    return null;
  }

  /// The logo for a car: [slug] if one was picked, else matched from [make].
  static Brand? forCar(String slug, String make) {
    if (slug.isNotEmpty) return bySlug(slug);
    final k = _key(make);
    if (k.isEmpty) return null;
    return _byKey[_alias[k] ?? k] ??
        _byKey[_key(make.split(RegExp(r'\s+')).first)];
  }
}

/// A logo on a light round badge, so dark logos stay visible on the theme.
class LogoBadge extends StatelessWidget {
  final Brand brand;
  final double size;
  const LogoBadge(this.brand, {super.key, this.size = 28});
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    padding: EdgeInsets.all(size * .12),
    decoration: const BoxDecoration(
      color: Color(0xFFF4F5F7),
      shape: BoxShape.circle,
    ),
    child: Image.asset(brand.asset, fit: BoxFit.contain),
  );
}
