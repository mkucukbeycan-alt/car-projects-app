// AI support, step 1 (owner 2026-12-17, "Build step 1 now"): the text the
// owner copies into any AI (ChatGPT, Gemini, Claude...) so he never has to
// re-tell a chat what the car is, and the reader of the CONCLUSION block
// the AI is asked to end with, so its findings come back one line at a
// time for his approval. Nothing here writes anything.
//
// Rules from the owner (brainstorm 2026-12-08, AI_TECHNICAL_ASSISTANT_VISION
// section 4): the AI answers from the records or says "not recorded",
// splits facts from its own reasoning, asks for evidence, and never decides:
// every conclusion waits for the owner. Prices are left out unless he ticks
// them.
import 'format.dart' show fmtD;
import 'models.dart';
import 'privacy.dart' show amountGone, withoutAmounts;
import 'systems.dart';
import 'tidy_car.dart' show factText, normNo, unitLines;

/// The AIs offered on the Ask page, with the page each one opens.
const aiChats = <String, String>{
  'ChatGPT': 'https://chatgpt.com/',
  'Gemini': 'https://gemini.google.com/app',
  'Claude': 'https://claude.ai/new',
};

/// What goes into the text, as ticked on the Ask page.
class BriefParts {
  final bool parts; // fitted parts and part numbers
  final bool spares; // spares and parts off the car, workshop stock
  final bool work; // work done
  final bool plans; // open wishlist lines and the maintenance plan
  final bool knowledge; // decisions, open questions, rejected ideas
  final bool prices; // amounts paid (off unless ticked)
  const BriefParts({
    this.parts = true,
    this.spares = true,
    this.work = true,
    this.plans = true,
    this.knowledge = true,
    this.prices = false,
  });
}

/// The owner's rules, first in every text. Owner 2026-12-17 after first
/// use: answers were not direct, so the AI gives a straight answer first
/// and uses its own knowledge for general facts; only what is on HIS car
/// must come from the records.
const aiRules = '''RULES FOR THIS CHAT
1. Give a direct answer first, then the reasons.
2. What is on my car, what I have in hand and what was done: take it only from the records below and the photos I attach. If it is not there, say "not recorded" and ask me.
3. General knowledge (catalogues, part numbers, fitment, specs, where to buy, how to do it): use your own knowledge and search freely.
4. Mark each point RECORD (from my records or photos) or GENERAL (your knowledge). Records marked "not sure" are unsure.
5. Look closely at any photos I attach. Ask for a photo or a part number when it would settle the question.
6. You propose; I approve every conclusion.''';

/// Asked at the end of every text, so the answer can be pasted back.
const conclusionAsk = '''WHEN WE FINISH
End your last answer with this block, one line per point, plain text:
CONCLUSION
DECIDED: <what we decided>
OPEN: <a question still to answer, and what is needed to answer it>
REJECTED: <an idea we dropped, and why>''';

/// The car facts card: who the car is and how it differs from the
/// factory. First in every text after the rules.
List<String> carFacts(Car car) => [
  [
    car.make,
    car.model,
    if (car.generation.isNotEmpty && !car.model.contains(car.generation))
      car.generation,
    if (car.year != null) '${car.year}',
  ].where((x) => x.isNotEmpty).join(' '),
  if (car.vin.isNotEmpty) 'VIN ${car.vin}',
  if (car.km != null)
    '${_km(car.km!)} km${car.kmTarih.isEmpty ? '' : ' on ${fmtD(car.kmTarih)}'}',
  for (final l in car.aiFacts.split('\n'))
    if (l.trim().isNotEmpty) l.trim().replaceFirst(RegExp(r'^[-•*]\s*'), ''),
  for (final s in car.spec)
    if (s.changed)
      '${s.key}: ${s.now}${s.factory.isEmpty ? '' : ' (factory: ${s.factory})'}',
];

String _km(int km) {
  final s = '$km';
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

String _short(String s, [int max = 220]) {
  final t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return t.length <= max ? t : '${t.substring(0, max - 1)}…';
}

String _join(List<String> xs) =>
    xs.where((x) => x.trim().isNotEmpty).map((x) => x.trim()).join(' · ');

/// True when a record with main system [main] and extra systems [also]
/// belongs in a text about [system] (null = the whole car).
bool _in(String? system, String main, [List<String> also = const []]) =>
    system == null || main == system || also.contains(system);

/// The system a free-text record (work done, wish, maintenance line)
/// belongs to, guessed from its words.
bool _textIn(String? system, Iterable<String> texts) =>
    system == null ||
    texts.any((t) => t.trim().isNotEmpty && systemOf('', t) == system);

/// One part line of the text. A unit's note (an engine's markings,
/// balance, donor: facts moved there by Tidy up) is told with it.
String _part(BuildItem b, [Set<String> units = const {}, bool full = false]) =>
    _join([
      b.unit.isEmpty || b.unit == b.name ? b.name : '${b.unit}: ${b.name}',
      if (b.number.isNotEmpty) 'no. ${b.number}',
      b.brand,
      if (b.maker.isNotEmpty && b.maker != 'Not known')
        makerLabels[b.maker] ?? '',
      ...b.tags,
      b.position,
      if (b.confidence != 'Confirmed') 'not sure',
      if (full && b.fittedOn.isNotEmpty) 'fitted ${fmtD(b.fittedOn)}',
      if (full && b.removedOn.isNotEmpty) 'removed ${fmtD(b.removedOn)}',
      if (full && b.catRef.isNotEmpty) 'catalogue: ${b.catRef}',
      if ((full || units.contains(b.id)) && b.note.trim().isNotEmpty)
        'notes: ${b.note.trim().replaceAll(RegExp(r'\s*\n\s*'), '; ')}',
    ]);

/// How many records of each kind a text would hold, for the ticks.
class BriefCounts {
  final int parts, spares, work, plans, knowledge;
  const BriefCounts(
    this.parts,
    this.spares,
    this.work,
    this.plans,
    this.knowledge,
  );
}

/// The records the text is built from, filtered to [system].
class BriefData {
  final List<BuildItem> fitted, absent, facts, off, coming;
  final List<Item> spares;
  final List<Job> jobs;
  final List<WishItem> wishes;
  final List<MaintItem> maint;
  final List<NoteEntry> notes;

  /// In the workshop, not tied to a car (owner 2026-12-17: the Megafuse
  /// on the workshop shelf was missed): stock parts and shelf items.
  final List<Item> workshop;
  final List<ShelfItem> shelf;

  /// Photos with something written on them (part number, note, caption),
  /// told in the text so the AI knows what was photographed.
  final List<CarPhoto> photos;

  BriefData({
    required String? system,
    required List<BuildItem> build,
    required List<Item> items,
    required List<Job> jobs,
    required List<WishItem> wishes,
    required List<MaintItem> maint,
    required List<NoteEntry> notes,
    List<Item> workshop = const [],
    List<ShelfItem> shelf = const [],
    List<CarPhoto> photos = const [],
  }) : fitted = [
         for (final b in build)
           if (b.isPart && b.place == 'Fitted' && _in(system, b.system, b.also))
             b,
       ],
       absent = [
         for (final b in build)
           if (b.isAbsent && _in(system, b.system, b.also)) b,
       ],
       facts = [
         for (final b in build)
           if (b.isFact && _in(system, b.system, b.also)) b,
       ],
       off = [
         for (final b in build)
           if (b.isPart &&
               (b.isOff || b.place == 'Spare') &&
               _in(system, b.system, b.also))
             b,
       ],
       coming = [
         for (final b in build)
           if (b.isPart &&
               (b.place == 'Ordered' || b.place == 'Planned') &&
               _in(system, b.system, b.also))
             b,
       ],
       spares = [
         for (final i in items)
           if ((i.inStock || i.state == 'Ordered') &&
               _textIn(system, ['${i.name} ${i.note}']))
             i,
       ],
       jobs = [
         for (final j in jobs)
           if (_textIn(system, [j.title, for (final l in j.lines) l.item])) j,
       ]..sort((a, b) => b.tarih.compareTo(a.tarih)),
       wishes = [
         for (final w in wishes)
           if (w.active && _textIn(system, [w.title, w.parts])) w,
       ],
       maint = [
         for (final m in maint)
           if (_textIn(system, [m.item, m.group])) m,
       ],
       notes = [
         for (final n in notes)
           // A saved chat is an AI's own words, not a record.
           if (n.kind != 'Change' && !n.isChat && _in(system, n.system, n.also))
             n,
       ]..sort((a, b) => b.tarih.compareTo(a.tarih)),
       workshop = [
         for (final i in workshop)
           if (i.carId.isEmpty &&
               (i.inStock || i.state == 'Ordered') &&
               _textIn(system, ['${i.name} ${i.note}']))
             i,
       ],
       shelf = [
         for (final x in shelf)
           if (!x.isUsedUp && _textIn(system, ['${x.name} ${x.kind}'])) x,
       ],
       photos = [
         for (final p in photos)
           if ((p.partNo.isNotEmpty || p.note.isNotEmpty) &&
               (system == null || p.inSystem(system)))
             p,
       ]..sort((a, b) => b.when.compareTo(a.when));

  BriefCounts get counts => BriefCounts(
    fitted.length + absent.length + facts.length,
    off.length + spares.length + coming.length + workshop.length + shelf.length,
    jobs.length,
    wishes.length + maint.length,
    notes.length,
  );
}

/// One record given to the in-app assistant, under the number it is asked
/// to name when it uses the record ("[R12]").
class BriefRecord {
  final int no;
  final String kind; // shown on the chip under an answer: "Work done"
  final String title;

  /// The record itself (BuildItem, Item, Job...), to open its page.
  final Object source;
  const BriefRecord(this.no, this.kind, this.title, this.source);
}

/// Most photo notes told to an AI: in a pasted text, and to the assistant.
const _photosPasted = 40, _photosAssistant = 300;

/// The photos listed for the assistant when a car has more than fit: those
/// with a part number or a note first, then those linked to something, then
/// the rest, each newest first.
List<CarPhoto> assistantPhotos(List<CarPhoto> all) {
  int rank(CarPhoto p) => p.partNo.isNotEmpty || p.note.isNotEmpty
      ? 0
      : p.items.isNotEmpty || p.parts.isNotEmpty || p.caption.isNotEmpty
      ? 1
      : 2;
  final l = [...all]
    ..sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      if (r != 0) return r;
      final w = b.when.compareTo(a.when);
      return w != 0 ? w : a.id.compareTo(b.id);
    });
  return l.take(_photosAssistant).toList();
}

/// The records for the in-app assistant (owner 2026-12-24): the same text
/// as [aiBrief] without the rules and the question, which are sent apart,
/// and with every record numbered. [photos] are all the car's photos: the
/// assistant can look at the ones listed. [documents] are the technical
/// ones it can open; papers of other kinds are left out here as well.
(String, List<BriefRecord>) assistantRecords({
  required Car car,
  required BriefData data,
  bool prices = false,
  List<CarPhoto> photos = const [],
  List<CarDoc> documents = const [],
}) {
  final records = <BriefRecord>[];
  final text = aiBrief(
    car: car,
    data: data,
    parts: BriefParts(prices: prices),
    numbered: records,
    looked: photos,
    documents: [
      for (final d in documents)
        if (technicalDocKinds.contains(d.kind)) d,
    ],
  );
  return (text, records);
}

/// The whole text to copy into an AI chat. With [numbered] it is the
/// assistant's version instead (see [assistantRecords]).
String aiBrief({
  required Car car,
  required BriefData data,
  required BriefParts parts,
  String? system,
  String focus = '',
  String question = '',
  List<CarPhoto> sent = const [],
  List<BriefRecord>? numbered,
  List<CarPhoto> looked = const [],
  List<CarDoc> documents = const [],
}) {
  final b = StringBuffer();
  final full = numbered != null;
  // The assistant reads every note whole; a pasted text has to stay short.
  String cut(String s, [int max = 220]) => _short(s, full ? 1 << 30 : max);
  final links = <int, _Links>{};
  final nos = <String, int>{};
  void head(String t) => b.write('\n$t\n');
  void line(String t) => b.write('- $t\n');
  void rec(
    String kind,
    String title,
    Object source,
    String t, [
    _Links linked = const [],
  ]) {
    if (numbered == null) return line(t);
    final no = numbered.length + 1;
    numbered.add(BriefRecord(no, kind, title, source));
    if (_key(source) case final k?) nos[k] = no;
    links[no] = linked;
    b.write('- [R$no] $t\u0001$no\u0001\n');
  }

  // A part on the parts list and the piece in stock are two records of one
  // thing: told as such, or an AI counts it twice (2027-01-01).
  final lineOf = <String, String>{
    for (final p in [...data.fitted, ...data.off, ...data.coming])
      for (final i in p.items) i: p.id,
  };
  const same = 'the same part as';
  _Links ofLine(BuildItem p) => [
    (same, [for (final i in p.items) 'i:$i']),
    ('fitted on', [if (p.on.isNotEmpty) 'b:${p.on}']),
  ];
  _Links ofItem(Item i) => [
    (same, [if (lineOf[i.id] case final l?) 'b:$l']),
    ('fitted on', [if (i.on.isNotEmpty) 'i:${i.on}']),
  ];

  final about = system ?? 'whole car';

  if (numbered == null) {
    b.writeln(aiRules);
  } else {
    b.writeln(
      'THE RECORDS OF THIS CAR. Not among them: registration, insurance, '
      'inspection, invoice and unsorted papers'
      '${parts.prices ? '' : ', and all prices and costs, which the owner '
                'left out of this question: "$amountGone" stands where a '
                'note named one'}.',
    );
    b.writeln(
      '"$same" between two records means one thing written down in two '
      'places, never two pieces.',
    );
  }
  head('CAR FACTS (always true, read these first)');
  for (final f in carFacts(car)) {
    line(f);
  }
  if (system != null) {
    b.writeln(
      'This chat is about the $system only. Other systems are left out, '
      'so "not recorded" here may mean "not about the $system".',
    );
  }
  if (focus.trim().isNotEmpty) {
    head('THIS CHAT STARTS FROM');
    b.writeln(focus.trim());
  }

  final units = {
    for (final p in [...data.fitted, ...data.off, ...data.coming])
      if (p.on.isNotEmpty) p.on,
    for (final p in [...data.fitted, ...data.off, ...data.coming])
      if (unitLines([p]).isNotEmpty) p.id,
  };
  if (parts.parts) {
    head('${about.toUpperCase()}: ON THE CAR NOW (${data.fitted.length})');
    if (data.fitted.isEmpty) b.writeln('(none recorded)');
    for (final p in data.fitted) {
      rec('On the car', p.name, p, _part(p, units, full), ofLine(p));
    }
    // Facts already copied into the car's facts card (Tidy up, owner
    // 2026-12-18) are not told twice.
    final card = normNo(car.aiFacts);
    final facts = [
      for (final p in data.facts)
        if (card.isEmpty || !card.contains(normNo(factText(p)))) p,
    ];
    if (facts.isNotEmpty) {
      head('${about.toUpperCase()}: RECORDED FACTS');
      for (final p in facts) {
        rec('Fact', p.name, p, _join([p.name, p.number, p.note]));
      }
    }
    if (data.absent.isNotEmpty) {
      head('KNOWN NOT TO BE ON THE CAR');
      for (final p in data.absent) {
        rec('Not on the car', p.name, p, _join([p.name, p.note]));
      }
    }
  }

  if (parts.spares) {
    final n = data.off.length + data.spares.length + data.coming.length;
    head('${about.toUpperCase()}: SPARES AND PARTS IN HAND ($n)');
    if (n == 0) b.writeln('(none recorded)');
    for (final p in data.off) {
      rec(
        'Off the car',
        p.name,
        p,
        _join([_part(p, units, full), 'off the car', p.fate]),
        ofLine(p),
      );
    }
    for (final i in data.spares) {
      rec(
        'Spare',
        i.name,
        i,
        _join([
          i.name,
          if (i.partNo.isNotEmpty) 'no. ${i.partNo}',
          i.brand,
          i.state == 'In stock' ? 'in hand, not fitted' : i.state,
          i.location,
          if (i.unsure) 'not sure',
          if (full) cut(i.note),
          if (parts.prices && i.unitCost != null) _money(i.unitCost!, i.pb),
        ]),
        ofItem(i),
      );
    }
    for (final p in data.coming) {
      rec(
        p.place,
        p.name,
        p,
        _join([_part(p, units, full), p.place.toLowerCase()]),
        ofLine(p),
      );
    }
    if (data.workshop.isNotEmpty || data.shelf.isNotEmpty) {
      head(
        'IN MY WORKSHOP, NOT TIED TO A CAR '
        '(${data.workshop.length + data.shelf.length}, usable on this car)',
      );
      for (final i in data.workshop) {
        rec(
          'Workshop',
          i.name,
          i,
          _join([
            i.name,
            if (i.partNo.isNotEmpty) 'no. ${i.partNo}',
            i.brand,
            i.state == 'In stock' ? 'in hand' : i.state,
            i.location,
            if (i.unsure) 'not sure',
            if (full) cut(i.note),
            if (parts.prices && i.unitCost != null) _money(i.unitCost!, i.pb),
          ]),
          ofItem(i),
        );
      }
      for (final x in data.shelf) {
        rec(
          'Shelf',
          x.name,
          x,
          _join([
            x.name,
            x.brand,
            x.kind,
            x.qty,
            x.place,
            'on the shelf',
            if (full && x.usedOn.isNotEmpty) 'used on: ${cut(x.usedOn)}',
            if (full) cut(x.note),
          ]),
        );
      }
    }
  }

  if (numbered != null && looked.isNotEmpty) {
    final list = assistantPhotos(looked);
    final names = {
      for (final p in [
        ...data.fitted,
        ...data.absent,
        ...data.facts,
        ...data.off,
        ...data.coming,
      ])
        p.id: p.name,
      for (final i in [...data.spares, ...data.workshop]) i.id: i.name,
    };
    head(
      'MY PHOTOS (${list.length} of ${looked.length}'
      '${list.length < looked.length ? ', the best described' : ''})',
    );
    for (final p in list) {
      final shows = {
        for (final id in [...p.items, ...p.parts]) ?names[id],
      }.take(6).join(', ');
      final title = [
        p.caption,
        p.partNo,
        shows,
        p.note,
        p.system,
      ].firstWhere((x) => x.trim().isNotEmpty, orElse: () => 'Photo');
      final text = _join([
        _photo(p, full),
        p.system,
        if (shows.isNotEmpty) 'shows: $shows',
      ]);
      rec('Photo', title, p, text.isEmpty ? 'nothing written on it' : text, [
        (
          'of',
          [
            for (final id in p.items) 'b:$id',
            for (final id in p.parts) 'i:$id',
          ],
        ),
      ]);
    }
  } else if (numbered == null && parts.parts && data.photos.isNotEmpty) {
    head('WHAT MY PHOTOS SHOW (${data.photos.length}, newest first)');
    for (final p in data.photos.take(_photosPasted)) {
      line(_photo(p));
    }
  }

  if (documents.isNotEmpty) {
    head('MY DOCUMENTS (${documents.length})');
    for (final d in documents) {
      rec(
        'Document',
        d.name,
        d,
        _join([
          d.kind,
          if (d.title.isNotEmpty) d.title,
          systemName('${d.data['system'] ?? ''}', '${d.title} ${d.note}'),
          d.note.trim().replaceAll(RegExp(r'\s+'), ' '),
          if (d.cars.isEmpty && d.fromLib) 'kept for the whole garage',
          if (!d.isReadable)
            d.link.isEmpty
                ? 'can\'t be opened here'
                : 'a web page, can\'t be opened here: ${d.link}',
        ]),
      );
    }
  }

  if (parts.work) {
    head('WORK DONE (${data.jobs.length}, newest first)');
    if (data.jobs.isEmpty) b.writeln('(none recorded)');
    for (final j in data.jobs) {
      final ls = [
        for (final l in j.lines)
          if (l.item.trim().isNotEmpty)
            parts.prices && l.tutar != null
                ? '${l.item.trim()} (${_money(l.tutar!, l.pb)})'
                : l.item.trim(),
      ];
      rec(
        'Work done',
        j.title,
        j,
        _join([
          j.tarih.isEmpty ? 'no date' : fmtD(j.tarih),
          j.title,
          if (j.km != null) '${_km(j.km!)} km',
        ]),
        [
          for (final (label, fitted) in [('fitted', true), ('took off', false)])
            (
              label,
              [
                for (final p in j.parts)
                  if (p.fitted == fitted)
                    p.item.isNotEmpty ? 'i:${p.item}' : 'b:${p.slot}',
              ],
            ),
          ('carried out', [for (final m in j.maint) 'm:$m']),
          ('photos', [for (final p in j.photos) 'p:$p']),
        ],
      );
      if (ls.isNotEmpty) b.writeln('    ${cut(ls.join('; '), 400)}');
      if (j.note.trim().isNotEmpty) b.writeln('    Note: ${cut(j.note)}');
    }
  }

  if (parts.plans && (data.wishes.isNotEmpty || data.maint.isNotEmpty)) {
    head('PLANNED (${data.wishes.length + data.maint.length})');
    for (final w in data.wishes) {
      rec(
        'Wishlist',
        w.title,
        w,
        _join([
          w.title,
          w.must ? 'must do' : '',
          w.status == 'Open' ? '' : w.status.toLowerCase(),
          if (w.why.isNotEmpty) 'why: ${cut(w.why, 160)}',
          if (w.parts.isNotEmpty) 'parts: ${cut(w.parts, 160)}',
          if (full) ...[
            if (w.when.isNotEmpty) 'when: ${cut(w.when)}',
            if (w.due.isNotEmpty) 'due ${fmtD(w.due)}',
            for (final n in w.needs)
              if (n.name.isNotEmpty)
                'needs: ${[n.name, n.partNo, cut(n.note)].where((x) => x.isNotEmpty).join(', ')}',
            if (w.note.isNotEmpty) 'note: ${cut(w.note)}',
          ],
        ]),
        [
          ('part of', [if (w.parent.isNotEmpty) 'w:${w.parent}']),
          (
            'waits for',
            [
              for (final (kind, id) in w.waitFor)
                '${kind == 'note' ? 'n' : 'w'}:$id',
            ],
          ),
          (
            'parts in hand for it',
            [
              for (final n in w.needs)
                for (final i in n.items) 'i:$i',
            ],
          ),
          ('photos', [for (final p in w.photos) 'p:$p']),
        ],
      );
    }
    for (final m in data.maint) {
      rec(
        'Maintenance',
        m.item,
        m,
        _join([
          'Maintenance: ${m.item}',
          if (m.every.isNotEmpty) 'every ${m.every}',
          if (full && m.lastDone != null) 'last done ${fmtD(m.lastDone!)}',
          if (full && m.planned.isNotEmpty) 'planned ${m.planned.join(', ')}',
          cut(m.note, 160),
        ]),
      );
    }
  }

  if (parts.knowledge) {
    head('KNOWLEDGE (${data.notes.length})');
    if (data.notes.isEmpty) b.writeln('(none recorded)');
    for (final n in data.notes) {
      final label = n.status == 'Rejected'
          ? 'REJECTED'
          : n.open
          ? 'OPEN'
          : switch (n.kind) {
              'Decision' => 'DECIDED',
              'Diagnostic' => 'FOUND',
              'Question' => 'ANSWERED',
              _ => 'NOTE',
            };
      final extra = n.kind == 'Decision' && n.status != 'Rejected'
          ? n.why
          : n.outcome.isNotEmpty
          ? n.outcome
          : n.why;
      rec(
        'Knowledge',
        n.title,
        n,
        _join([
          '$label${n.tarih.isEmpty ? '' : ' ${fmtD(n.tarih)}'}: ${n.title}',
          if (extra.isNotEmpty) cut(extra),
          if (full)
            for (final x in {n.why, n.outcome})
              if (x.isNotEmpty && x != extra) cut(x),
          if (n.alt.isNotEmpty) 'not chosen: ${cut(n.alt, 160)}',
          if (n.confidence == 'Hypothesis') 'not confirmed',
          if (n.from.isNotEmpty && n.from != 'app') 'from ${n.from}',
          // Owner 2027-01-01: his decision, where it came from and whether
          // it was checked are three different things.
          if (n.isAi && !n.open)
            n.confidence == 'Confirmed'
                ? 'accepted and checked by me'
                : 'accepted by me, not checked',
        ]),
      );
    }
  }

  if (numbered != null) {
    // A fitted piece has no record of its own: its line stands for it.
    for (final e in lineOf.entries) {
      if (nos['b:${e.value}'] case final no?) {
        nos.putIfAbsent('i:${e.key}', () => no);
      }
    }
    final text = b.toString().replaceAllMapped(RegExp('\u0001(\\d+)\u0001'), (
      m,
    ) {
      final no = int.parse(m[1]!);
      return [
        for (final (label, keys) in links[no]!)
          if ({for (final k in keys) ?nos[k]}..remove(no) case final to
              when to.isNotEmpty)
            ' · $label ${to.map((n) => '[R$n]').join(' ')}',
      ].join();
    });
    return parts.prices ? text : withoutAmounts(text);
  }

  if (sent.isNotEmpty) {
    head('PHOTOS ATTACHED TO THIS MESSAGE (${sent.length}, in this order)');
    for (var i = 0; i < sent.length; i++) {
      b.writeln('${i + 1}. ${_photo(sent[i])}');
    }
  }

  // The question is his own words of this moment: nothing is taken out.
  final records = parts.prices ? b.toString() : withoutAmounts(b.toString());
  b
    ..clear()
    ..write(records);
  head('MY QUESTION');
  b.writeln(question.trim().isEmpty ? '(I will ask in the chat.)' : question);
  b.write('\n$conclusionAsk\n');
  return b.toString();
}

/// An assistant's answer, ready to show.
class AssistantReply {
  /// The answer without its CONCLUSION block and without record numbers
  /// that don't exist.
  final String text;

  /// The records it named, in the order named, each once.
  final List<BriefRecord> used;

  /// True when it named a number that is not among the records.
  final bool unknown;
  const AssistantReply(this.text, this.used, this.unknown);
}

final _refs = RegExp(r'[ \t]*\[\s*(R\s*\d+(?:\s*[,;]\s*R?\s*\d+)*)\s*\]');
final _conclusionStart = RegExp(
  r'^[\s>*_#\-]*conclusions?[\s*_:]*(?:$|(?=\**\s*(?:decided|open|rejected)\b))',
  caseSensitive: false,
  multiLine: true,
);

/// [answer] without its record numbers, for reading outside this chat.
String withoutRefs(String answer) => answer.replaceAll(_refs, '');

/// Reads [answer]: which of [records] it used, and the text to show, with
/// each "[R12]" turned into the number of its chip below the answer.
AssistantReply readReply(String answer, List<BriefRecord> records) {
  var text = answer.replaceAll('\r', '');
  final heads = _conclusionStart.allMatches(text);
  if (heads.isNotEmpty && readConclusion(text).isNotEmpty) {
    text = text.substring(0, heads.last.start);
  }
  final byNo = {for (final r in records) r.no: r};
  final used = <BriefRecord>[];
  var unknown = false;
  text = text.replaceAllMapped(_refs, (m) {
    final out = <int>[];
    for (final d in RegExp(r'\d+').allMatches(m[1]!)) {
      final r = byNo[int.tryParse(d[0]!)];
      if (r == null) {
        unknown = true;
        continue;
      }
      if (!used.contains(r)) used.add(r);
      out.add(used.indexOf(r) + 1);
    }
    return out.isEmpty ? '' : ' [${out.join(', ')}]';
  });
  return AssistantReply(text.trim(), used, unknown);
}

/// What a record is linked to: (how, keys of the other records).
typedef _Links = List<(String, List<String>)>;

/// The key a record is linked by; null for kinds nothing links to.
String? _key(Object source) => switch (source) {
  final BuildItem x => 'b:${x.id}',
  final Item x => 'i:${x.id}',
  final CarPhoto x => 'p:${x.id}',
  final WishItem x => 'w:${x.id}',
  final MaintItem x => 'm:${x.id}',
  final NoteEntry x => 'n:${x.id}',
  _ => null,
};

String _photo(CarPhoto p, [bool full = false]) => _join([
  p.when.isEmpty ? '' : fmtD(p.when),
  p.caption,
  p.role,
  if (p.partNo.isNotEmpty) 'part no. seen: ${p.partNo}',
  _short(p.note, full ? 1 << 30 : 160),
]);

String _money(double v, String pb) =>
    '${v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2)} $pb';

// ---------------- reading the answer back ----------------

/// The kinds of line in a CONCLUSION block.
const conclusionKinds = ['Decided', 'Open', 'Rejected'];

/// One line of an AI's CONCLUSION block, before the owner approves it.
class ConclusionLine {
  final String kind; // one of conclusionKinds
  final String text;
  const ConclusionLine(this.kind, this.text);
  @override
  String toString() => '$kind: $text';
}

final _label = RegExp(
  r'^[\s>*_#\-•\d.)]*\**\s*(decided|decision|open|open question|rejected)\s*\**\s*[:\-–]\s*\**\s*(.*)$',
  caseSensitive: false,
);
final _heading = RegExp(
  r'^[\s>*_#\-]*\**\s*conclusions?\s*\**\s*:?\s*\**\s*$',
  caseSensitive: false,
);

/// A CONCLUSION heading followed on the same line by its first label
/// ("CONCLUSION DECIDED: …").
final _inlineHeading = RegExp(
  r'(conclusions?)[\s*_:]*(?=\**\s*(?:decided|decision|open|rejected)\b)',
  caseSensitive: false,
);

/// A label in capitals after some text on the same line ("… OPEN: …").
final _inlineLabel = RegExp(
  r'''([^\s*_>\-•])[ \t]+(\**)(DECIDED|DECISION|OPEN QUESTION|OPEN|REJECTED)(\**)[ \t]*:''',
);

/// Owner 2026-12-22: Gemini wrote "CONCLUSION DECIDED: … OPEN: …
/// REJECTED: …" on one line. Each label is put on its own line before the
/// block is read. Only labels in capitals with a colon count mid-line, so
/// ordinary words such as "open" in a sentence are left alone.
String splitLabels(String text) => text
    .replaceAllMapped(_inlineHeading, (m) => '${m[1]}\n')
    .replaceAllMapped(_inlineLabel, (m) => '${m[1]}\n${m[2]}${m[3]}${m[4]}:');

/// Reads the lines of the CONCLUSION block in [answer]. Without a
/// CONCLUSION heading, the labelled lines anywhere in the text are read.
/// A line that carries on the one before it (no label) is joined to it.
List<ConclusionLine> readConclusion(String answer) {
  var lines = splitLabels(answer.replaceAll('\r', '')).split('\n');
  final start = lines.lastIndexWhere((l) => _heading.hasMatch(l));
  if (start >= 0) lines = lines.sublist(start + 1);
  final out = <(String, StringBuffer)>[];
  var blank = 0;
  for (final raw in lines) {
    final l = raw.trim();
    if (l.isEmpty) {
      blank++;
      continue;
    }
    final m = _label.firstMatch(l);
    if (m != null) {
      final k = m.group(1)!.toLowerCase();
      final kind = k.startsWith('decid')
          ? 'Decided'
          : k.startsWith('open')
          ? 'Open'
          : 'Rejected';
      out.add((kind, StringBuffer(_clean(m.group(2)!))));
      blank = 0;
    } else if (out.isNotEmpty && blank == 0 && !l.startsWith('```')) {
      out.last.$2.write(' ${_clean(l)}');
    } else if (start >= 0 && out.isNotEmpty) {
      break; // the block ended
    }
  }
  return [
    for (final (k, t) in out)
      if (t.toString().trim().isNotEmpty &&
          !RegExp(r'^<.*>$').hasMatch(t.toString().trim()))
        ConclusionLine(k, t.toString().trim()),
  ];
}

String _clean(String s) => s
    .replaceAll(RegExp(r'\*\*|__'), '')
    .replaceFirst(RegExp(r'^[-•*]\s+'), '')
    .trim();

/// The notebook entry saved when the owner approves [line], told by
/// [from] (the AI) about [system] on [today].
Map<String, dynamic> conclusionNote(
  ConclusionLine line, {
  required String text,
  required String from,
  required String today,
  String? system,
  String question = '',
  String answer = '',
}) {
  final t = text.trim();
  // A short first sentence is the title; a long line keeps the rest as
  // its reason.
  final cut = RegExp(r'^(.{12,140}?[.;!?])\s+(.+)$').firstMatch(t);
  final title = t.length <= 140 || cut == null ? t : cut.group(1)!;
  final rest = t.length <= 140 || cut == null ? '' : cut.group(2)!;
  final sys = system ?? systemOf('', t);
  return {
    'kind': line.kind == 'Open' ? 'Question' : 'Decision',
    'tarih': today,
    'title': title,
    'group': '',
    'system': sys,
    if (line.kind == 'Open') 'outcome': rest else 'why': rest,
    // Accepted is not proven: the owner marks it Confirmed himself.
    'confidence': 'Unknown',
    'status': switch (line.kind) {
      'Open' => 'Open',
      'Rejected' => 'Rejected',
      _ => 'Settled',
    },
    'from': from,
    'approved': today,
    'src': aiSrc,
    // Owner 2026-12-22: keep what was asked and the whole reply with the
    // lines saved from it, to read again later.
    if (question.trim().isNotEmpty) 'question': question.trim(),
    if (answer.trim().isNotEmpty) 'answer': answer.trim(),
  };
}
