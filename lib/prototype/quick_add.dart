// D. Quick Add: eight kinds of entry, one short form each. Only the first
// field is required. The car comes from where you are; date is today;
// system and subject are suggested from the words, never demanded.
// Everything else waits behind "More details".
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'demo_data.dart';
import 'ui.dart';

enum AddKind {
  photo,
  finding,
  purchase,
  workDone,
  future,
  measurement,
  document,
  question,
}

AddKind addKindOf(String s) =>
    AddKind.values.firstWhere((k) => k.name == s, orElse: () => AddKind.photo);

extension AddKindText on AddKind {
  String get label => switch (this) {
    AddKind.photo => 'Photo',
    AddKind.finding => 'Note or finding',
    AddKind.purchase => 'Purchase',
    AddKind.workDone => 'Work done',
    AddKind.future => 'Future work or wish',
    AddKind.measurement => 'Measurement',
    AddKind.document => 'Document',
    AddKind.question => 'Technical question',
  };
  String get short => switch (this) {
    AddKind.photo => 'Photo',
    AddKind.finding => 'Note',
    AddKind.purchase => 'Purchase',
    AddKind.workDone => 'Work done',
    AddKind.future => 'Future work',
    AddKind.measurement => 'Measure',
    AddKind.document => 'Document',
    AddKind.question => 'Question',
  };
  IconData get icon => switch (this) {
    AddKind.photo => Icons.photo_camera_outlined,
    AddKind.finding => Icons.edit_note,
    AddKind.purchase => Icons.shopping_bag_outlined,
    AddKind.workDone => Icons.build_outlined,
    AddKind.future => Icons.event_note_outlined,
    AddKind.measurement => Icons.straighten,
    AddKind.document => Icons.description_outlined,
    AddKind.question => Icons.help_outline,
  };

  /// Where it is kept, in existing records (see the reuse assessment).
  String get storedAs => switch (this) {
    AddKind.photo => 'Saved as a car photo; tag it now or later.',
    AddKind.finding => 'Saved as a notebook note. It creates no work.',
    AddKind.purchase =>
      'The price goes to the private costs; the part goes on the shelf.',
    AddKind.workDone =>
      'Saved as work done; it can complete a planned item or a service.',
    AddKind.future => 'Saved as planned work at the necessity you choose.',
    AddKind.measurement => 'Saved as a dated finding with its value and unit.',
    AddKind.document => 'Saved in the car\'s documents.',
    AddKind.question => 'Opens an investigation. Nothing is committed.',
  };
}

/// The Add sheet, from the global bar or any page.
Future<void> showQuickAdd(
  BuildContext context,
  DVehicle? vehicle, {
  String? subject,
}) => showModalBottomSheet(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  constraints: const BoxConstraints(maxWidth: 640),
  builder: (s) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: QuickAddGrid(vehicle: vehicle, subject: subject, sheet: s),
    ),
  ),
);

/// The same grid as a page, for links and screenshots.
class QuickAddPage extends StatelessWidget {
  final DVehicle? vehicle;
  const QuickAddPage({super.key, this.vehicle});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Add')),
    body: Column(
      children: [
        const DemoBanner(),
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: QuickAddGrid(vehicle: vehicle),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class QuickAddGrid extends StatefulWidget {
  final DVehicle? vehicle;
  final String? subject;
  final BuildContext? sheet;
  const QuickAddGrid({super.key, this.vehicle, this.subject, this.sheet});
  @override
  State<QuickAddGrid> createState() => _QuickAddGridState();
}

class _QuickAddGridState extends State<QuickAddGrid> {
  late DVehicle? car = widget.vehicle;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'ADD TO',
        style: const TextStyle(
          fontSize: 12,
          letterSpacing: 1.2,
          color: PL.muted,
        ),
      ),
      const SizedBox(height: 6),
      // The car is preselected inside a car; from the garage, one tap picks it.
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final v in vehicles)
            ChoiceChip(
              label: Text(
                v.car.name
                    .replaceAll(' C4S Cabriolet', '')
                    .replaceAll('Mercedes-Benz ', 'Mercedes '),
              ),
              selected: car?.id == v.id,
              onSelected: (_) => setState(() => car = v),
            ),
          ChoiceChip(
            label: const Text('Workshop'),
            selected: car == null,
            onSelected: (_) => setState(() => car = null),
          ),
        ],
      ),
      if (widget.subject != null) ...[
        const SizedBox(height: 6),
        Text(
          'Linked to: ${subjectById(widget.subject!)?.title ?? ''}',
          style: const TextStyle(fontSize: 12.5, color: brass),
        ),
      ],
      const SizedBox(height: 14),
      LayoutBuilder(
        builder: (context, box) {
          final cols = box.maxWidth > 520 ? 4 : 2;
          final w = (box.maxWidth - (cols - 1) * 8) / cols;
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in AddKind.values)
                SizedBox(
                  width: w,
                  height: 84,
                  child: Material(
                    color: PL.surface,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        if (widget.sheet != null) Navigator.pop(widget.sheet!);
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            settings: RouteSettings(
                              name: '/add/${car?.id ?? 'garage'}/${k.name}',
                            ),
                            builder: (_) => QuickAddForm(
                              kind: k,
                              vehicle: car,
                              subject: widget.subject,
                            ),
                          ),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Icon(
                              k.icon,
                              color: k == AddKind.photo ? PL.red : brass,
                              size: 26,
                            ),
                            Text(
                              k.label,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );
}

/// The short form for one kind of entry.
class QuickAddForm extends StatefulWidget {
  final AddKind kind;
  final DVehicle? vehicle;
  final String? subject;
  const QuickAddForm({
    super.key,
    required this.kind,
    this.vehicle,
    this.subject,
  });
  @override
  State<QuickAddForm> createState() => _QuickAddFormState();
}

class _QuickAddFormState extends State<QuickAddForm> {
  Need need = Need.wish;
  String when = 'No date';
  bool toShelf = true;
  bool more = false;
  String? done;

  AddKind get k => widget.kind;
  String get carName => widget.vehicle?.car.name ?? 'Workshop';

  /// Example text per kind, so the demo shows the suggestions working.
  String get _example => switch (k) {
    AddKind.photo => '',
    AddKind.finding =>
      widget.vehicle?.id == 'mustang'
          ? 'Two unmarked wires at the bulkhead connector'
          : 'Coolant tank seam still damp after a long drive',
    AddKind.purchase =>
      widget.vehicle?.id == 'mustang'
          ? 'Throwout bearing'
          : 'Pierburg water pump',
    AddKind.workDone =>
      widget.vehicle?.id == 'mercedes'
          ? 'Winter tyres fitted'
          : 'Replaced coolant expansion tank',
    AddKind.future =>
      widget.vehicle?.id == 'mustang'
          ? 'Rebuild the steering box'
          : 'Fit the black radio trim',
    AddKind.measurement =>
      widget.vehicle?.id == 'mustang'
          ? 'Pivot ball to bearing face'
          : 'Tyre tread, front left',
    AddKind.document => '',
    AddKind.question =>
      widget.vehicle?.id == 'mustang'
          ? 'Does the V8 fork fit the V6 bellhousing with a different pivot?'
          : 'Is the tank seam stain a leak or old residue?',
  };

  String get _suggested => switch (widget.vehicle?.id) {
    'mustang' =>
      k == AddKind.finding || k == AddKind.question
          ? 'Electrical'
          : 'Drivetrain › Clutch',
    'mercedes' => 'Chassis › Wheels & tyres',
    _ => 'Engine › Cooling',
  };

  @override
  Widget build(BuildContext context) {
    final fields = <Widget>[
      _carLine(),
      const SizedBox(height: 14),
      ...switch (k) {
        AddKind.photo => _photo(),
        AddKind.finding => [_text('What did you find?', _example, lines: 3)],
        AddKind.purchase => _purchase(),
        AddKind.workDone => _workDone(),
        AddKind.future => _future(),
        AddKind.measurement => _measurement(),
        AddKind.document => _document(),
        AddKind.question => [
          _text('What do you want to find out?', _example, lines: 3),
        ],
      },
      if (k != AddKind.photo && k != AddKind.document) _suggestion(),
      const SizedBox(height: 8),
      _more(),
      const SizedBox(height: 8),
      Row(
        children: [
          const Icon(Icons.info_outline, size: 15, color: PL.muted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              k.storedAs,
              style: const TextStyle(fontSize: 12, color: PL.muted),
            ),
          ),
        ],
      ),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(k.label)),
      body: Column(
        children: [
          const DemoBanner(),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: fields,
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 608),
                child: SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton(
                    onPressed: () {
                      demoSnack(
                        context,
                        'Demo: nothing is saved in the prototype.',
                      );
                    },
                    child: const Text('Save', style: TextStyle(fontSize: 16)),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _carLine() => Row(
    children: [
      const Icon(Icons.directions_car_outlined, size: 18, color: PL.muted),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          '$carName · today',
          style: const TextStyle(fontSize: 13.5, color: PL.muted),
        ),
      ),
      TextButton(
        onPressed: () => demoSnack(context, 'Demo: change car or date.'),
        child: const Text('Change'),
      ),
    ],
  );

  Widget _text(
    String label,
    String value, {
    int lines = 1,
    String? hint,
    TextInputType? type,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      initialValue: value,
      minLines: lines,
      maxLines: lines + 2,
      keyboardType: type,
      decoration: InputDecoration(labelText: label, hintText: hint),
    ),
  );

  Widget _suggestion() => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        const Text(
          'Suggested:',
          style: TextStyle(fontSize: 12.5, color: PL.muted),
        ),
        InputChip(
          avatar: const Icon(
            Icons.auto_awesome_outlined,
            size: 15,
            color: brass,
          ),
          label: Text(_suggested),
          onPressed: () {},
          onDeleted: () {},
        ),
        if (widget.vehicle?.subjects.isNotEmpty ?? false)
          InputChip(
            avatar: const Icon(Icons.hub_outlined, size: 15, color: brass),
            label: Text(
              subjectById(widget.subject ?? widget.vehicle!.subjects.first)!
                  .title,
            ),
            onPressed: () {},
            onDeleted: () {},
          ),
      ],
    ),
  );

  List<Widget> _photo() => [
    Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 110,
            child: FilledButton(
              onPressed: () => demoSnack(context, 'Demo: opens the camera.'),
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.photo_camera, size: 34),
                  SizedBox(height: 6),
                  Text('Take photo'),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SizedBox(
            height: 110,
            child: OutlinedButton(
              onPressed: () => demoSnack(
                context,
                'Demo: opens the gallery (several at once).',
              ),
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.photo_library_outlined, size: 30),
                  SizedBox(height: 6),
                  Text('From gallery'),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
    const SizedBox(height: 14),
    _text(
      'What does it show? (optional)',
      '',
      hint: 'e.g. part number on the water pump',
    ),
    const Text(
      'Photos can be tagged later from the gallery.',
      style: TextStyle(fontSize: 12, color: PL.muted),
    ),
  ];

  List<Widget> _purchase() => [
    _text('What did you buy?', _example),
    Row(
      children: [
        Expanded(
          flex: 3,
          child: _text('Price (optional)', '', type: TextInputType.number),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DropdownButtonFormField<String>(
              initialValue: 'TL',
              items: [
                for (final c in const ['TL', 'USD', 'EUR'])
                  DropdownMenuItem(value: c, child: Text(c)),
              ],
              onChanged: (_) {},
            ),
          ),
        ),
      ],
    ),
    _text('From (optional)', '', hint: 'Shop or seller'),
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      value: toShelf,
      onChanged: (x) => setState(() => toShelf = x),
      title: const Text('It is a part: put it on the shelf'),
      subtitle: const Text(
        'Off for labour, shipping or fees',
        style: TextStyle(fontSize: 12),
      ),
    ),
    if (widget.vehicle?.work.any((w) => w.parts.isNotEmpty) ?? false) ...[
      const Text(
        'Is it for planned work?',
        style: TextStyle(fontSize: 13, color: PL.muted),
      ),
      Wrap(
        spacing: 8,
        children: [
          for (final w
              in widget.vehicle!.work
                  .where((w) => w.parts.any((p) => !p.have))
                  .take(2))
            FilterChip(
              label: Text(w.title),
              selected: w.need == Need.better,
              onSelected: (_) {},
            ),
        ],
      ),
      const SizedBox(height: 8),
    ],
    const Row(
      children: [
        Icon(Icons.lock_outline, size: 14, color: PL.muted),
        SizedBox(width: 6),
        Expanded(
          child: Text(
            'The price is private: it appears only in Finances.',
            style: TextStyle(fontSize: 12, color: PL.muted),
          ),
        ),
      ],
    ),
    const SizedBox(height: 8),
  ];

  List<Widget> _workDone() => [
    _text('What was done?', _example),
    if (widget.vehicle != null) ...[
      const Text(
        'Does this complete something?',
        style: TextStyle(fontSize: 13, color: PL.muted),
      ),
      const SizedBox(height: 4),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final t in [
            ...widget.vehicle!.maint.take(2).map((m) => m.item),
            ...widget.vehicle!.work
                .where((w) => w.need != Need.wish)
                .take(1)
                .map((w) => w.title),
            'Nothing planned',
          ])
            ChoiceChip(
              label: Text(t),
              selected: done == t,
              onSelected: (_) => setState(() => done = t),
            ),
        ],
      ),
      const SizedBox(height: 12),
    ],
    _text('Odometer (optional)', '', type: TextInputType.number, hint: 'km'),
  ];

  List<Widget> _future() => [
    _text('What would you like to do?', _example),
    const Text(
      'How necessary?',
      style: TextStyle(fontSize: 13, color: PL.muted),
    ),
    const SizedBox(height: 6),
    Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        for (final n in [Need.wish, Need.better, Need.must])
          ChoiceChip(
            label: Text(n.label),
            selected: need == n,
            selectedColor: needColor(n).withValues(alpha: .35),
            onSelected: (_) => setState(() => need = n),
          ),
      ],
    ),
    Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 12),
      child: Text(
        need.hint,
        style: const TextStyle(fontSize: 12, color: PL.muted),
      ),
    ),
    const Text(
      'When? (optional)',
      style: TextStyle(fontSize: 13, color: PL.muted),
    ),
    const SizedBox(height: 6),
    Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        for (final w in const [
          'No date',
          'Next workshop visit',
          'This season',
          'When a good one turns up',
        ])
          ChoiceChip(
            label: Text(w),
            selected: when == w,
            onSelected: (_) => setState(() => when = w),
          ),
      ],
    ),
    const SizedBox(height: 12),
  ];

  List<Widget> _measurement() => [
    _text('What did you measure?', _example),
    Row(
      children: [
        Expanded(
          flex: 3,
          child: _text(
            'Value',
            widget.vehicle?.id == 'mustang' ? '98' : '',
            type: TextInputType.number,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DropdownButtonFormField<String>(
              initialValue: 'mm',
              items: [
                for (final u in const [
                  'mm',
                  'bar',
                  'psi',
                  'Nm',
                  'V',
                  'Ω',
                  '°C',
                  'km',
                ])
                  DropdownMenuItem(value: u, child: Text(u)),
              ],
              onChanged: (_) {},
            ),
          ),
        ),
      ],
    ),
    _text('Note (optional)', '', hint: 'How or where it was measured'),
  ];

  List<Widget> _document() => [
    SizedBox(
      height: 96,
      child: OutlinedButton.icon(
        onPressed: () =>
            demoSnack(context, 'Demo: photograph a paper or choose a PDF.'),
        icon: const Icon(Icons.upload_file, size: 28),
        label: const Text('Photograph or choose a file'),
      ),
    ),
    const SizedBox(height: 14),
    _text(
      'Title (optional)',
      '',
      hint: 'Read from the file name if left empty',
    ),
    const Text(
      'Kind (suggested from the file)',
      style: TextStyle(fontSize: 13, color: PL.muted),
    ),
    const SizedBox(height: 6),
    Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        for (final d in const [
          'Insurance',
          'Inspection',
          'Invoice',
          'Manual',
          'Other',
        ])
          ChoiceChip(
            label: Text(d),
            selected: d == 'Invoice',
            onSelected: (_) {},
          ),
      ],
    ),
    const SizedBox(height: 12),
    _text('Renewal date (optional)', '', hint: 'Only for papers that expire'),
  ];

  Widget _more() => Theme(
    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
    child: ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: const Text('More details', style: TextStyle(fontSize: 14)),
      subtitle: const Text(
        'All optional: add now or later',
        style: TextStyle(fontSize: 12, color: PL.muted),
      ),
      children: [
        for (final f in switch (k) {
          AddKind.photo => [
            'Purpose (condition, before, after, part number…)',
            'Part or subject it shows',
            'Date taken, if not today',
          ],
          AddKind.purchase => [
            'Quantity and unit price',
            'Part number and brand',
            'Receipt photo',
          ],
          AddKind.workDone => [
            'Parts used from the shelf',
            'Photos',
            'Who did it',
          ],
          AddKind.future => [
            'Parts needed and where to get them',
            'Subject or package it belongs to',
            'Why',
          ],
          AddKind.question => [
            'What has been tried',
            'Where the idea came from (ChatGPT, Gemini, manual…)',
            'Photos',
          ],
          _ => ['System or part', 'Photos', 'Source and confidence'],
        })
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.add, size: 18, color: PL.muted),
            title: Text(f),
          ),
      ],
    ),
  );
}
