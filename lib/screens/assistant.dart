// The in-app assistant (owner 2026-12-24): ask Claude or Gemini about a car
// and get an answer from its records, with the records it used below it.
// One button for each AI, so every question is sent to the one tapped and
// to no other. It never writes a record: what is worth keeping goes through
// "Save an AI answer", one line at a time, and "Save chat" keeps the whole
// chat to read again (owner 2027-01-01).
import 'package:garage_money/garage_money.dart' show todayStr;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../ai_brief.dart';
import '../assistant.dart';
import '../models.dart';
import '../net_photo.dart';
import '../privacy.dart' show withoutAmounts;
import '../store.dart';
import '../systems.dart';
import '../theme.dart';
import '../widgets.dart';
import 'assistant_preview.dart';
import 'ask_ai.dart' show SaveAnswerPage, lastAi, lastSystem;
import 'build_sheet.dart' show PhotoPage;
import 'docs.dart' show openDoc;
import 'document_page.dart';
import 'inventory.dart' show ItemPage;
import 'jobs.dart' show JobEditor;
import 'maint.dart' show MaintEditor;
import 'notebook.dart' show NoteEditor, WishEditor;
import 'part_record.dart' show PartRecordPage;
import 'workshop.dart' show ShelfEditor;

/// The page of the record [r] as it is now; null when it is gone.
Widget? recordPage(Store st, Car car, BriefRecord r) {
  T? now<T>(Iterable<T> all, String Function(T) id, String want) =>
      all.where((x) => id(x) == want).firstOrNull;
  switch (r.source) {
    case final BuildItem b:
      final x = now(st.buildOf(car.id), (x) => x.id, b.id);
      return x == null ? null : PartRecordPage(car: car, itemId: x.id);
    case final Item i:
      final x = now(st.items, (x) => x.id, i.id);
      return x == null ? null : ItemPage(item: x);
    case final ShelfItem s:
      final x = now(st.shelf, (x) => x.id, s.id);
      return x == null ? null : ShelfEditor(item: x);
    case final CarPhoto p:
      final x = now(st.photosOf(car.id), (x) => x.id, p.id);
      return x == null ? null : PhotoPage(car: car, photo: x);
    case final Job j:
      final x = now(st.jobsOf(car.id), (x) => x.id, j.id);
      return x == null ? null : JobEditor(car: car, job: x);
    case final WishItem w:
      final x = now(st.wishOf(car.id), (x) => x.id, w.id);
      return x == null ? null : WishEditor(car: car, item: x);
    case final MaintItem m:
      final x = now(st.maintOf(car.id), (x) => x.id, m.id);
      return x == null ? null : MaintEditor(car: car, item: x);
    case final NoteEntry n:
      final x = now(st.notesOf(car.id), (x) => x.id, n.id);
      return x == null ? null : NoteEditor(car: car, note: x);
  }
  return null;
}

class AssistantPage extends StatefulWidget {
  final Car car;

  /// Text to start the question box with.
  final String question;

  /// What the question starts from, e.g. a wishlist line, in plain words.
  final String focus;
  const AssistantPage({
    super.key,
    required this.car,
    this.question = '',
    this.focus = '',
  });
  @override
  State<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends State<AssistantPage> {
  late final question = TextEditingController(text: widget.question);
  final scroll = ScrollController();

  /// Off every time the page opens, like everywhere else for AIs.
  var prices = false;
  var web = Web.auto;
  late String focus = widget.focus.trim();

  /// Photos he picked for the next question, by id.
  var picked = <String>{};

  AssistantChat get chat =>
      assistantChats.putIfAbsent(widget.car.id, AssistantChat.new);

  @override
  void dispose() {
    question.dispose();
    scroll.dispose();
    super.dispose();
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && scroll.hasClients) {
      scroll.jumpTo(scroll.position.maxScrollExtent);
    }
  });

  /// Everything one question sends, as it is now: used to send it and to
  /// show it first ("See what is sent").
  Outgoing _outgoing(Ai ai, String q) {
    final st = StoreScope.of(context);
    final car = st.car(widget.car.id) ?? widget.car;
    final (text, records) = assistantRecords(
      car: car,
      prices: prices,
      photos: st.photosOf(car.id),
      documents: st.technicalDocsOf(car.id),
      data: BriefData(
        system: null,
        build: st.buildOf(car.id),
        items: st.itemsOf(car.id),
        jobs: st.jobsOf(car.id),
        wishes: st.wishOf(car.id),
        maint: st.maintOf(car.id),
        notes: st.notesOf(car.id),
        workshop: st.items,
        shelf: st.shelf,
        photos: st.photosOf(car.id),
      ),
    );
    final photos = photoLinks(records, picked: picked, prices: prices);
    final attached = [
      for (final r in records)
        if (r.source case final CarPhoto p)
          if (picked.contains(p.id) && photos.containsKey('${r.no}')) r.no,
    ];
    final missing = picked.length - attached.length;
    final sent = [
      if (focus.isNotEmpty)
        'This question starts from: ${prices ? focus : withoutAmounts(focus)}',
      if (attached.isNotEmpty)
        'I attached ${attached.length == 1 ? 'a photo' : '${attached.length} photos'}'
            ' to this question.',
      if (missing > 0)
        '${missing == 1 ? 'A photo' : '$missing photos'} I picked could not '
            'be attached: you have not seen ${missing == 1 ? 'it' : 'them'}.',
      q,
    ].join('\n\n');
    return Outgoing(
      turn: Turn(
        ai,
        web,
        q,
        records,
        sent: sent,
        picked: picked,
        missing: missing,
        prices: prices,
        recordsText: text,
      ),
      messages: chat.messages(sent, text, ai: ai, prices: prices),
      photos: photos,
      attached: attached,
      documents: documentLinks(records),
    );
  }

  void _preview() => openPage(
    context,
    SentPreview(make: (ai) => _outgoing(ai, question.text.trim())),
  );

  Future<void> _ask(Ai ai) async {
    final q = question.text.trim();
    if (q.isEmpty) return snack(context, 'Write your question first.');
    final c = chat;
    final out = _outgoing(ai, q);
    final turn = out.turn;
    setState(() {
      c.turns.add(turn);
      question.clear();
      // A forced search is for one question: it costs a little each time.
      if (web == Web.on) web = Web.auto;
      picked = {};
    });
    _toEnd();
    var error = '';
    AssistantAnswer? answer;
    try {
      answer = await askAssistant(
        ai: ai,
        web: turn.web,
        records: turn.recordsText,
        messages: out.messages,
        photos: out.photos,
        attached: out.attached,
        documents: out.documents,
      );
    } on AssistantException catch (e) {
      error = e.message;
    } catch (_) {
      error = '${ai.label} could not be asked. Try again.';
    }
    if (!c.finish(turn, answer: answer, error: error) || !mounted) return;
    if (answer != null) {
      focus = '';
    } else {
      _giveBack(turn);
    }
    _toEnd();
  }

  /// A question that failed or was stopped comes back, to send again to
  /// either AI.
  void _giveBack(Turn t) {
    if (question.text.isNotEmpty) return;
    question.text = t.question;
    if (picked.isEmpty) setState(() => picked = {...t.picked});
  }

  /// Stops waiting. What was sent can't be called back.
  void _stop(Turn t) {
    chat.finish(t, error: 'Stopped. The question was already sent.');
    _giveBack(t);
  }

  void _saveChat() {
    final c = chat;
    final again = c.savedAs != null;
    final done = c.answered;
    c.savedAs = StoreScope.of(
      context,
    ).saveChat(widget.car.id, chatNote(done, today: todayStr()), id: c.savedAs);
    setState(() => c.savedAnswers = done.length);
    snack(
      context,
      again ? 'Saved chat brought up to date.' : 'Chat saved in Knowledge.',
    );
  }

  void _save(Turn t) {
    lastAi = t.ai.label;
    lastSystem[widget.car.id] = null;
    final a = t.answer!;
    openPage(
      context,
      SaveAnswerPage(
        car: widget.car,
        question: t.question,
        initial: [
          withoutRefs(a.text).trim(),
          if (a.sources.isNotEmpty)
            'Web sources:\n${a.sources.map((s) => '${s.title}: ${s.url}').join('\n')}',
        ].join('\n\n'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: chat, builder: (c, _) => _page(c));

  Widget _page(BuildContext context) {
    final st = StoreScope.of(context);
    final car = st.car(widget.car.id) ?? widget.car;
    final turns = chat.turns;
    final waiting = turns.any((t) => t.waiting);
    return Scaffold(
      appBar: AppBar(
        title: Text('Assistant · ${car.title}'),
        actions: [
          if (chat.answered.isNotEmpty)
            TextButton.icon(
              key: const Key('assistant-save-chat'),
              icon: Icon(
                chat.saved ? Icons.bookmark_added : Icons.bookmark_add_outlined,
                size: 20,
              ),
              label: Text(chat.saved ? 'Saved' : 'Save chat'),
              onPressed: waiting || chat.saved ? null : _saveChat,
            ),
          if (turns.isNotEmpty)
            IconButton(
              tooltip: 'New chat',
              icon: const Icon(Icons.add_comment_outlined),
              onPressed: waiting
                  ? null
                  : () => setState(
                      () => assistantChats[car.id] = AssistantChat(),
                    ),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: turns.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(28),
                        child: Text(
                          'Ask about this car. The answer comes from your '
                          'records and shows which ones it used. It can '
                          'look at the photos you saved on this car and read '
                          'your manuals, catalogues and wiring diagrams. '
                          'It can\'t change anything.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: PL.muted, height: 1.45),
                        ),
                      ),
                    )
                  : ListView(
                      controller: scroll,
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                      children: [
                        for (final t in turns)
                          _TurnView(
                            car: car,
                            turn: t,
                            onSave: () => _save(t),
                            onStop: () => _stop(t),
                          ),
                      ],
                    ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (focus.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        'About: $focus',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: PL.muted, fontSize: 12.5),
                      ),
                    ),
                  TextField(
                    key: const Key('assistant-question'),
                    controller: question,
                    minLines: 1,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      hintText: 'Ask about this car…',
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text(
                        'Search the web:',
                        style: TextStyle(color: PL.muted, fontSize: 13),
                      ),
                      for (final w in Web.values)
                        ChoiceChip(
                          key: Key('assistant-web-${w.name}'),
                          label: Text(w.label),
                          selected: web == w,
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) => setState(() => web = w),
                        ),
                      ActionChip(
                        key: const Key('assistant-photos'),
                        avatar: const Icon(Icons.photo_outlined, size: 18),
                        label: Text(
                          picked.isEmpty
                              ? 'Pick photos'
                              : '${picked.length} photo'
                                    '${picked.length == 1 ? '' : 's'}',
                        ),
                        visualDensity: VisualDensity.compact,
                        onPressed: () async {
                          final p = await openPage<Set<String>>(
                            context,
                            PickAssistantPhotos(car: car, picked: picked),
                          );
                          if (p != null && mounted) setState(() => picked = p);
                        },
                      ),
                      FilterChip(
                        key: const Key('assistant-prices'),
                        label: const Text('Send prices'),
                        selected: prices,
                        visualDensity: VisualDensity.compact,
                        onSelected: (v) => setState(() => prices = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      for (final ai in Ai.values) ...[
                        Expanded(
                          child: FilledButton.icon(
                            key: Key('assistant-ask-${ai.name}'),
                            icon: const Icon(Icons.send, size: 18),
                            label: Text('Ask ${ai.label}'),
                            onPressed: waiting ? null : () => _ask(ai),
                          ),
                        ),
                        if (ai != Ai.values.last) const SizedBox(width: 8),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${prices ? 'Prices go along with this question.' : 'Amounts are taken out of your records and notes, and out of '
                              'this chat when you switch to the other AI, but '
                              'not out of the question you write now.'} '
                    'Everything goes only to the one you tap. Registration, '
                    'insurance and invoices are never offered.',
                    style: const TextStyle(color: PL.muted, fontSize: 12),
                  ),
                  InkWell(
                    key: const Key('assistant-preview'),
                    onTap: _preview,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        'See what is sent',
                        style: TextStyle(color: PL.blue, fontSize: 13),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TurnView extends StatelessWidget {
  final Car car;
  final Turn turn;
  final VoidCallback onSave;
  final VoidCallback onStop;
  const _TurnView({
    required this.car,
    required this.turn,
    required this.onSave,
    required this.onStop,
  });

  void _open(BuildContext context, BriefRecord r) {
    if (r.source case final CarDoc d) {
      if (d.isReadable) {
        openDoc(context, d);
      } else if (d.link.isNotEmpty) {
        _web(context, Uri.parse(d.link));
      } else {
        snack(context, 'This file can\'t be opened here.');
      }
      return;
    }
    final page = recordPage(StoreScope.of(context), car, r);
    if (page == null) return snack(context, 'This record is no longer there.');
    openPage(context, page);
  }

  Future<void> _web(BuildContext context, Uri url) async {
    final ok = await launchUrl(url, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) snack(context, 'Could not open the page.');
  }

  @override
  Widget build(BuildContext context) {
    const small = TextStyle(color: PL.muted, fontSize: 12.5, height: 1.4);
    final a = turn.answer;
    final reply = a == null ? null : readReply(a.text, turn.records);
    final seen = [
      for (final r in turn.records)
        if (r.source is CarPhoto && (a?.seen.contains(r.no) ?? false)) r,
    ];
    final keep = a == null ? 0 : readConclusion(a.text).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Container(
            margin: const EdgeInsets.only(left: 48, top: 10, bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: PL.surface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: SelectableText(turn.question),
          ),
        ),
        Container(
          margin: const EdgeInsets.only(right: 16),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          decoration: BoxDecoration(
            color: PL.surface2,
            border: Border.all(color: PL.border),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                turn.ai.label,
                style: const TextStyle(
                  color: PL.yellow,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              if (turn.waiting)
                Row(
                  children: [
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${turn.ai.label} is reading your records. This can '
                        'take a few minutes.',
                        style: small,
                      ),
                    ),
                    TextButton(
                      key: const Key('assistant-stop'),
                      onPressed: onStop,
                      child: const Text('Stop'),
                    ),
                  ],
                ),
              if (turn.error.isNotEmpty)
                Text(turn.error, style: const TextStyle(color: PL.orange)),
              if (a != null && reply != null) ...[
                SelectableText.rich(
                  TextSpan(children: boldSpans(reply.text)),
                  style: const TextStyle(height: 1.4),
                ),
                if (a.cut)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'The answer was cut short. Ask it to go on.',
                      style: small,
                    ),
                  ),
                const SizedBox(height: 10),
                Text(
                  reply.used.isEmpty
                      ? 'It named none of your records for this answer.'
                      : 'Your records it used:',
                  style: small,
                ),
                if (reply.unknown)
                  const Text(
                    'It also named a record that does not exist. Check this '
                    'answer.',
                    style: TextStyle(color: PL.orange, fontSize: 12.5),
                  ),
                if (reply.used.isNotEmpty) const SizedBox(height: 4),
                for (final (i, r) in reply.used.indexed)
                  _Source(
                    icon: Icons.description_outlined,
                    text: '${i + 1}. ${r.kind} · ${r.title}',
                    onTap: () => _open(context, r),
                  ),
                if (photosText(turn).isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    photosText(turn),
                    style: a.unopened + turn.missing > 0
                        ? small.copyWith(color: PL.orange)
                        : small,
                  ),
                ],
                if (seen.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final r in seen)
                        GestureDetector(
                          onTap: () => _open(context, r),
                          child: _Thumb(r.source as CarPhoto, size: 72),
                        ),
                    ],
                  ),
                ],
                if (a.pages.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Text('Read in your documents:', style: small),
                  for (final r in turn.records)
                    if (a.pages[r.no] case final pages?)
                      if (r.source case final CarDoc d) ...[
                        const SizedBox(height: 4),
                        Text(r.title, style: const TextStyle(fontSize: 13.5)),
                        Wrap(
                          spacing: 6,
                          children: [
                            for (final p in [...pages]..sort())
                              ActionChip(
                                key: Key('assistant-page-${r.no}-$p'),
                                avatar: const Icon(
                                  Icons.menu_book_outlined,
                                  size: 16,
                                ),
                                label: Text('File page $p'),
                                visualDensity: VisualDensity.compact,
                                onPressed: () => openPage(
                                  context,
                                  DocumentPageView(doc: d, page: p),
                                ),
                              ),
                          ],
                        ),
                      ],
                ],
                if (a.unopenedDocs > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      a.unopenedDocs == 1
                          ? 'A document could not be opened, or not all of it.'
                          : '${a.unopenedDocs} documents could not be opened, '
                                'or not all of them.',
                      style: const TextStyle(color: PL.orange, fontSize: 12.5),
                    ),
                  ),
                if (a.noWeb)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '${turn.ai.label} did not allow a web search, so it '
                      'answered without. A free key can\'t search.',
                      style: small,
                    ),
                  )
                else if (a.searches > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Searched the web (${a.searches})'
                    '${a.sources.isEmpty ? ', named no page.' : ':'}',
                    style: small,
                  ),
                  // Google asks for its search terms to be shown as links.
                  for (final q in a.queries)
                    if (turn.ai == Ai.gemini)
                      _Source(
                        icon: Icons.search,
                        text: q,
                        onTap: () => _web(
                          context,
                          Uri.https('www.google.com', '/search', {'q': q}),
                        ),
                      )
                    else
                      Text('“$q”', style: small),
                  for (final s in a.sources)
                    _Source(
                      icon: Icons.public,
                      text: '${s.title} · ${Uri.parse(s.url).host}',
                      onTap: () => _web(context, Uri.parse(s.url)),
                    ),
                ] else if (turn.web == Web.on)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text('It did not search the web.', style: small),
                  ),
                if (usageText(turn).isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(usageText(turn), style: small),
                  ),
                if (keep > 0) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                    label: Text(
                      keep == 1
                          ? 'Review 1 line to keep'
                          : 'Review $keep lines to keep',
                    ),
                    onPressed: onSave,
                  ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  final CarPhoto photo;
  final double size;
  const _Thumb(this.photo, {required this.size});

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(8),
    child: SizedBox(
      width: size,
      height: size,
      child: NetPhoto(
        imageUrl: photo.thumb.isNotEmpty ? photo.thumb : photo.url,
        fit: BoxFit.cover,
      ),
    ),
  );
}

/// Picks photos of the car for the next question; closes with their ids.
class PickAssistantPhotos extends StatefulWidget {
  final Car car;
  final Set<String> picked;
  const PickAssistantPhotos({
    super.key,
    required this.car,
    required this.picked,
  });
  @override
  State<PickAssistantPhotos> createState() => _PickAssistantPhotosState();
}

class _PickAssistantPhotosState extends State<PickAssistantPhotos> {
  late final picked = {...widget.picked};
  String? system;

  void _tap(CarPhoto p) {
    if (!picked.remove(p.id)) {
      if (picked.length >= maxAssistantPhotos) {
        return snack(context, 'Up to $maxAssistantPhotos photos at once.');
      }
      picked.add(p.id);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    // Only photos the assistant is told about can be picked.
    final all = assistantPhotos(StoreScope.of(context).photosOf(widget.car.id))
      ..sort((a, b) => b.when.compareTo(a.when));
    final shown = [
      for (final p in all)
        if (system == null || p.inSystem(system!)) p,
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text('Photos · ${picked.length} of $maxAssistantPhotos'),
        actions: [
          TextButton(
            key: const Key('assistant-photos-done'),
            onPressed: () => Navigator.pop(context, picked),
            child: const Text('Done'),
          ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final s in [null, ...systems])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(s ?? 'All'),
                      selected: s == system,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => setState(() => system = s),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: shown.isEmpty
                ? const Center(
                    child: Text(
                      'No photos here.',
                      style: TextStyle(color: PL.muted),
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.all(12),
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 130,
                          mainAxisSpacing: 6,
                          crossAxisSpacing: 6,
                        ),
                    itemCount: shown.length,
                    itemBuilder: (context, i) {
                      final p = shown[i];
                      final on = picked.contains(p.id);
                      return GestureDetector(
                        key: Key('assistant-photo-${p.id}'),
                        onTap: () => _tap(p),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _Thumb(p, size: 130),
                            Positioned(
                              right: 4,
                              top: 4,
                              child: Icon(
                                on
                                    ? Icons.check_circle
                                    : Icons.radio_button_unchecked,
                                color: on ? PL.purple : Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Text with its **bold** words in bold.
List<TextSpan> boldSpans(String text) => [
  for (final (i, part) in text.split('**').indexed)
    if (part.isNotEmpty)
      TextSpan(
        text: part,
        style: i.isOdd ? const TextStyle(fontWeight: FontWeight.w700) : null,
      ),
];

class _Source extends StatelessWidget {
  final IconData icon;
  final String text;
  final VoidCallback onTap;
  const _Source({required this.icon, required this.text, required this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 16, color: PL.blue),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: PL.blue, fontSize: 13.5),
            ),
          ),
        ],
      ),
    ),
  );
}
