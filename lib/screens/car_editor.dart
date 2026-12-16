// Add or change a car: identity, status, sale, and the deposit interest its
// money is compared with.
import 'package:garage_money/garage_money.dart';
import 'package:material_ui/material_ui.dart';

import '../bay_picture.dart';
import '../car_files.dart';
import '../edit.dart';
import '../silhouettes.dart';
import '../logos.dart';
import '../photos.dart';
import '../format.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class CarEditor extends StatefulWidget {
  final Car? car;
  const CarEditor({super.key, this.car});
  @override
  State<CarEditor> createState() => _CarEditorState();
}

class _CarEditorState extends State<CarEditor> {
  late final c = widget.car;
  late final name = TextEditingController(text: c?.name);
  late final make = TextEditingController(text: c?.make);
  late final model = TextEditingController(text: c?.model);
  late final year = TextEditingController(text: c?.year?.toString());
  late final plate = TextEditingController(text: c?.plate);
  late final vin = TextEditingController(text: c?.vin);
  late final color = TextEditingController(text: c?.color);
  late final notes = TextEditingController(text: c?.notes);
  late final km = TextEditingController(text: c?.km?.toString() ?? '');
  late final projects = TextEditingController(text: c?.projects.join(', '));
  late final faiz = TextEditingController(text: _pct(c?.faiz ?? .4));
  late final stopaj = TextEditingController(text: _pct(c?.stopaj ?? .12));
  late final salePrice = TextEditingController(
    text: c?.saleTutar == null ? '' : amountText(c!.saleTutar, ''),
  );
  late CarStatus status = c?.status ?? CarStatus.garage;
  late final generation = TextEditingController(text: c?.generation);
  late String condition = c?.condition ?? '';
  late String saleDate = c?.saleTarih ?? '';
  late String salePb = c?.salePb ?? 'TL';
  late String currency = c?.currency ?? 'USD';
  late String photo = c?.photo ?? '';
  late String thumb = c?.thumb ?? '';
  late String logo = c?.logo ?? '';
  late String bay = c?.bay ?? '';
  late int? paint = c?.paint;
  bool deleting = false;
  bool bayUploading = false;
  String? _newId;
  bool uploading = false;

  String _id(Store st) => c?.id ?? (_newId ??= st.newCarId());

  Future<void> _pickPhoto() async {
    final st = StoreScope.of(context);
    final bytes = await pickPhoto(context);
    if (bytes == null || !mounted) return;
    setState(() => uploading = true);
    try {
      final (p, t) = await uploadCarPhoto(st.uid, _id(st), bytes);
      if (mounted) {
        setState(() {
          photo = p;
          thumb = t;
        });
      }
    } catch (e) {
      if (mounted) snack(context, 'Could not upload the photo: $e');
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  Future<void> _pickLogo() async {
    final got = await showDialog<String>(
      context: context,
      builder: (d) => _LogoPicker(current: logo),
    );
    if (got != null) setState(() => logo = got);
  }

  @override
  void initState() {
    super.initState();
    for (final t in [make, model, name, year]) {
      t.addListener(() => setState(() {}));
    }
  }

  static String _pct(double v) =>
      (v * 100).toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');

  Future<void> _save() async {
    final st = StoreScope.of(context);
    final f = parseNum(faiz.text), s = parseNum(stopaj.text);
    final price = parseAmt(salePrice.text);
    if (!(f >= 0) || !(s >= 0)) {
      return snack(context, 'Check the interest fields.');
    }
    if (price.err) return snack(context, 'Check the sale price.');
    if (name.text.trim().isEmpty && make.text.trim().isEmpty) {
      return snack(context, 'Give the car a name.');
    }
    final sold = status == CarStatus.sold;
    // Becoming Sold: its spare parts may stay in the garage (owner
    // 2026-12-08). Asked per part; only their place changes.
    final spares = c == null || c!.status == CarStatus.sold || !sold
        ? const <Item>[]
        : [
            for (final i in st.itemsOf(c!.id))
              if (!i.fitted && i.state != 'Sold') i,
          ];
    Map<String, String>? fate;
    if (spares.isNotEmpty) {
      fate = await _askSpares(spares);
      if (fate == null || !mounted) return;
    }
    st.saveCar(
      {
        'name': name.text,
        'make': make.text,
        'model': model.text,
        'year': int.tryParse(year.text.trim()),
        'plate': plate.text,
        'vin': vin.text,
        'color': color.text,
        'notes': notes.text,
        'km': int.tryParse(km.text.replaceAll(RegExp(r'[.,\s]'), '')),
        if (int.tryParse(km.text.replaceAll(RegExp(r'[.,\s]'), '')) != c?.km)
          'kmTarih': todayStr(),
        'photo': photo,
        'thumb': thumb,
        'logo': logo,
        'bay': bay,
        'paint': paint,
        'status': status.key,
        'generation': generation.text.trim(),
        'condition': condition,
        'currency': currency,
        'faiz': f / 100,
        'stopaj': s / 100,
        'projects': [
          for (final p in projects.text.split(','))
            if (p.trim().isNotEmpty) p.trim(),
        ],
        'saleTarih': sold ? saleDate : null,
        'saleTutar': sold ? price.v : null,
        'salePb': sold ? salePb : null,
      },
      id: _id(st),
      isNew: c == null,
    );
    if (fate != null) {
      List<Item> by(String f) => [
        for (final i in spares)
          if (fate![i.id] == f) i,
      ];
      st.sellSpares(
        c!,
        withCar: by('car'),
        stay: by('stay'),
        moveCost: by('cost'),
        date: saleDate.isEmpty ? todayStr() : saleDate,
      );
    }
    Navigator.pop(context);
  }

  /// What happens to each spare part of the car being sold (owner
  /// 2026-12-08, asked per part): part id -> 'car' (goes with the car),
  /// 'stay' (stays in the garage, cost stays with the car) or 'cost' (stays,
  /// its cost moves to the garage). Null when cancelled (nothing saved).
  Future<Map<String, String>?> _askSpares(List<Item> spares) {
    final fate = {for (final i in spares) i.id: 'stay'};
    bool priced(Item i) =>
        i.costCar == c!.id && i.cost.isNotEmpty && (i.unitCost ?? 0) > 0;
    return showDialog<Map<String, String>>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: const Text('Spare parts of this car'),
          content: SizedBox(
            width: 460,
            child: ListView(
              shrinkWrap: true,
              children: [
                const Text(
                  'For each part: does it go with the car, or stay in the '
                  'garage? A part that stays can take its cost with it, for '
                  'a later car. The purchase stays in this car\'s costs as '
                  'it was paid.',
                  style: TextStyle(fontSize: 13),
                ),
                for (final i in spares) ...[
                  const SizedBox(height: 12),
                  Text(
                    i.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final (k, l) in [
                        ('car', 'Goes with the car'),
                        ('stay', 'Stays, cost stays with this car'),
                        if (priced(i)) ('cost', 'Stays, cost moves to garage'),
                      ])
                        ChoiceChip(
                          label: Text(l),
                          selected: fate[i.id] == k,
                          onSelected: (_) => set(() => fate[i.id] = k),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, fate),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete() async {
    final st = StoreScope.of(context);
    final id = c!.id;
    final n = st.costsOf(id).length;
    if (!await confirm(
      context,
      'Delete ${c!.title}?',
      'This deletes the car with its $n cost(s), budget, build sheet, '
          'photos, notebook, wishlist and papers, and their files. Spare '
          'parts and library items stay in the garage. It cannot be undone.',
    )) {
      return;
    }
    setState(() => deleting = true);
    final r = await st.deleteCar(id);
    if (!mounted) return;
    setState(() => deleting = false);
    final messenger = ScaffoldMessenger.of(context);
    if (r.partial) {
      // Part of it is gone on the server (audit IV-03): never "not deleted".
      snack(
        context,
        'The deletion stopped part way: about ${r.partlyDeleted} of '
        '${r.recordCount} records were deleted (${r.batchesDone} of '
        '${r.batches} steps). Delete the car again to finish; Data checks › '
        'Past runs shows it too. (${r.error})',
      );
      return;
    }
    if (r.records == SyncState.failed) {
      snack(context, 'The car was not deleted: ${r.error}');
      return;
    }
    Navigator.of(context)
      ..pop()
      ..pop();
    if (r.filesKept.isNotEmpty) {
      messenger.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 12),
          content: Text(
            'Car deleted (${r.recordCount} records). ${r.filesKept} '
            'Clean them up later in Settings › Data checks › Past runs.',
          ),
        ),
      );
      return;
    }
    if (r.filesLeft.isEmpty) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Deleted: ${r.recordCount} records, ${r.filesRemoved} files.',
          ),
        ),
      );
      return;
    }
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 12),
        content: Text(
          'Car deleted. ${r.filesLeft.length} of its files could not be '
          'removed (no signal?). They stay in storage until you retry in '
          'Settings › Data checks › Past runs.',
        ),
      ),
    );
  }

  Future<void> _pickBay() async {
    final st = StoreScope.of(context);
    final bytes = await pickPhoto(context);
    if (bytes == null || !mounted) return;
    setState(() => bayUploading = true);
    try {
      final url = await uploadBayPicture(st.uid, _id(st), bytes);
      if (mounted) setState(() => bay = url);
    } catch (e) {
      if (mounted) snack(context, 'Could not upload the picture: $e');
    } finally {
      if (mounted) setState(() => bayUploading = false);
    }
  }

  /// The side view that stands in the car's bay on the garage home.
  Widget _bayRow() {
    final preview = Car('', {
      'name': name.text,
      'make': make.text,
      'model': model.text,
      'year': int.tryParse(year.text.trim()),
      'bay': bay,
      'paint': paint,
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Picture in the garage',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        const Text(
          'Pick a body style and paint colour, or upload your own side view '
          'with no background (most phone galleries can lift the car out of '
          'a photo: long-press the car, then save the cut-out).',
          style: TextStyle(color: PL.muted, fontSize: 12),
        ),
        const SizedBox(height: 8),
        Container(
          height: 90,
          width: double.infinity,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: const Color(0xFF2A2B2E),
            borderRadius: BorderRadius.circular(10),
          ),
          child: bayUploading
              ? const Center(child: CircularProgressIndicator())
              : BayPicture(preview),
        ),
        Wrap(
          spacing: 4,
          children: [
            TextButton.icon(
              onPressed: bayUploading ? null : _pickBay,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: const Text('Upload side view'),
            ),
            PopupMenuButton<String>(
              tooltip: 'Built-in pictures',
              onSelected: (v) => setState(() => bay = v),
              itemBuilder: (_) => [
                for (final e in bodyStyles.entries)
                  PopupMenuItem(value: 'body:${e.key}', child: Text(e.value)),
                const PopupMenuDivider(),
                for (final e in bundledBays.entries)
                  PopupMenuItem(value: 'asset:${e.key}', child: Text(e.value)),
              ],
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Text('Body style'),
              ),
            ),
            if (bay.isNotEmpty)
              TextButton(
                onPressed: () => setState(() => bay = ''),
                child: const Text('Automatic'),
              ),
          ],
        ),
        const Text('Paint colour', style: TextStyle(color: PL.muted)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('As pictured'),
              selected: paint == null,
              onSelected: (_) => setState(() => paint = null),
            ),
            for (final (n, v) in paintColours)
              Tooltip(
                message: n,
                child: InkWell(
                  onTap: () => setState(() => paint = v),
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: Color(v),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: paint == v ? PL.red : PL.border,
                        width: paint == v ? 3 : 1,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _photoRow() {
    final brand = Logos.forCar(logo, make.text);
    return Row(
      children: [
        InkWell(
          onTap: uploading ? null : _pickPhoto,
          borderRadius: BorderRadius.circular(10),
          child: Stack(
            alignment: Alignment.center,
            children: [
              CarThumb(thumb, size: 96),
              if (uploading) const CircularProgressIndicator(),
              if (!uploading && thumb.isEmpty)
                const Positioned(
                  bottom: 6,
                  child: Text('Add photo', style: TextStyle(fontSize: 11)),
                ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextButton.icon(
                onPressed: uploading ? null : _pickPhoto,
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(thumb.isEmpty ? 'Add photo' : 'Change photo'),
              ),
              if (thumb.isNotEmpty)
                TextButton.icon(
                  onPressed: () => setState(() {
                    photo = '';
                    thumb = '';
                  }),
                  icon: const Icon(Icons.hide_image_outlined),
                  label: const Text('Remove photo'),
                ),
              TextButton.icon(
                onPressed: _pickLogo,
                icon: brand == null
                    ? const Icon(Icons.verified_outlined)
                    : LogoBadge(brand, size: 24),
                label: Text(
                  brand == null
                      ? 'Pick brand logo'
                      : logo.isEmpty
                      ? '${brand.name} (from make)'
                      : brand.name,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    name.dispose();
    make.dispose();
    model.dispose();
    year.dispose();
    plate.dispose();
    vin.dispose();
    color.dispose();
    notes.dispose();
    km.dispose();
    projects.dispose();
    faiz.dispose();
    stopaj.dispose();
    salePrice.dispose();
    generation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget field(
      TextEditingController ctl,
      String label, {
      TextInputType? kb,
      String? suffix,
      String? help,
      int lines = 1,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: ctl,
        keyboardType: kb,
        maxLines: lines,
        minLines: 1,
        decoration: InputDecoration(
          labelText: label,
          suffixText: suffix,
          helperText: help,
        ),
      ),
    );
    const dec = TextInputType.numberWithOptions(decimal: true);
    return Scaffold(
      appBar: AppBar(
        title: Text(c == null ? 'Add car' : 'Edit car'),
        actions: [
          if (c != null)
            IconButton(
              tooltip: 'Delete car',
              icon: const Icon(Icons.delete_outline),
              onPressed: deleting ? null : _delete,
            ),
          TextButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _photoRow(),
          const SizedBox(height: 12),
          _bayRow(),
          const SizedBox(height: 16),
          field(name, 'Name', help: 'e.g. Mustang II Ghia'),
          Row(
            children: [
              Expanded(child: field(make, 'Make')),
              const SizedBox(width: 12),
              Expanded(child: field(model, 'Model')),
              const SizedBox(width: 12),
              SizedBox(
                width: 90,
                child: field(year, 'Year', kb: TextInputType.number),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(child: field(plate, 'Plate')),
              const SizedBox(width: 12),
              Expanded(child: field(color, 'Colour')),
            ],
          ),
          field(generation, 'Generation', help: 'e.g. 997.1, Mustang II'),
          field(vin, 'VIN / chassis no'),
          field(km, 'Km now', kb: TextInputType.number, suffix: 'km'),
          const Text('Condition', style: TextStyle(color: PL.muted)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final k in carConditions)
                ChoiceChip(
                  label: Text(k),
                  selected: condition == k,
                  onSelected: (on) => setState(() => condition = on ? k : ''),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SegmentedButton<CarStatus>(
            segments: [
              for (final s in CarStatus.values)
                ButtonSegment(value: s, label: Text(s.label)),
            ],
            selected: {status},
            onSelectionChanged: (v) => setState(() => status = v.first),
          ),
          if (status == CarStatus.sold) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.event),
                  label: Text(saleDate.isEmpty ? 'Sale date' : fmtD(saleDate)),
                  onPressed: () async {
                    final p = await showDatePicker(
                      context: context,
                      initialDate:
                          DateTime.tryParse(saleDate) ?? DateTime.now(),
                      firstDate: DateTime(1990),
                      lastDate: DateTime.now().add(const Duration(days: 30)),
                    );
                    if (p != null) setState(() => saleDate = todayStr(p));
                  },
                ),
                const SizedBox(width: 12),
                Expanded(child: field(salePrice, 'Sold for', kb: dec)),
                const SizedBox(width: 8),
                DropdownButton<String>(
                  value: salePb,
                  items: [
                    for (final p in currencies)
                      DropdownMenuItem(value: p, child: Text(p)),
                  ],
                  onChanged: (v) => setState(() => salePb = v!),
                ),
              ],
            ),
            const Text(
              'Deposit interest stops at the sale date.',
              style: TextStyle(fontSize: 12),
            ),
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Show this car\'s costs in',
                  style: TextStyle(fontSize: 15),
                ),
              ),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'USD', label: Text('USD')),
                  ButtonSegment(value: 'EUR', label: Text('EUR')),
                ],
                selected: {currency},
                onSelectionChanged: (v) => setState(() => currency = v.first),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.only(top: 4, bottom: 16),
            child: Text(
              'Each payment is converted at the rate of the day it was paid. '
              'Deposit interest uses the TCMB monthly rates once they are '
              'loaded (Settings > Exchange rates); the yearly rate below is '
              'used only until then.',
              style: TextStyle(fontSize: 12),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: field(
                  faiz,
                  'Deposit interest / year',
                  kb: dec,
                  suffix: '%',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: field(stopaj, 'Stopaj', kb: dec, suffix: '%'),
              ),
            ],
          ),
          field(
            projects,
            'Projects',
            help: 'Tags that group costs, comma separated, e.g. V8',
          ),
          field(notes, 'Notes', lines: 4),
        ],
      ),
    );
  }
}

class _LogoPicker extends StatefulWidget {
  final String current;
  const _LogoPicker({required this.current});
  @override
  State<_LogoPicker> createState() => _LogoPickerState();
}

class _LogoPickerState extends State<_LogoPicker> {
  String q = '';

  @override
  Widget build(BuildContext context) {
    final list = Logos.all
        .where(
          (b) => q.isEmpty || b.name.toLowerCase().contains(q.toLowerCase()),
        )
        .toList();
    return AlertDialog(
      title: const Text('Brand logo'),
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      content: SizedBox(
        width: 360,
        height: 440,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search brands',
              ),
              onChanged: (v) => setState(() => q = v.trim()),
            ),
            ListTile(
              leading: const Icon(Icons.auto_awesome_outlined),
              title: const Text('Automatic, from the make'),
              selected: widget.current.isEmpty,
              onTap: () => Navigator.pop(context, ''),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: list.length,
                itemBuilder: (_, i) => ListTile(
                  leading: LogoBadge(list[i], size: 32),
                  title: Text(list[i].name),
                  selected: list[i].slug == widget.current,
                  onTap: () => Navigator.pop(context, list[i].slug),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
