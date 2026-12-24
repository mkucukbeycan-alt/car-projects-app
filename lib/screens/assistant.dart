// The in-app assistant (owner 2026-12-24): ask Claude or Gemini about a car
// and get an answer from its records, with the records it used below it.
// One button for each AI, so every question is sent to the one tapped and
// to no other. It never writes a record: what is worth keeping goes through
// "Save an AI answer", one line at a time.
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../ai_brief.dart';
import '../assistant.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'ask_ai.dart' show SaveAnswerPage, lastAi, lastSystem;
import 'build_sheet.dart' show PhotoPage;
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

  Future<void> _ask(Ai ai) async {
    final q = question.text.trim();
    if (q.isEmpty) return snack(context, 'Write your question first.');
    final st = StoreScope.of(context);
    final car = st.car(widget.car.id) ?? widget.car;
    final (text, records) = assistantRecords(
      car: car,
      prices: prices,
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
    final c = chat;
    final sent = focus.isEmpty ? q : 'This question starts from: $focus\n\n$q';
    final messages = c.messages(sent, text);
    final turn = Turn(ai, web, q, records, sent: sent);
    setState(() {
      c.turns.add(turn);
      question.clear();
      // A forced search is for one question: it costs a little each time.
      if (web == Web.on) web = Web.auto;
    });
    _toEnd();
    try {
      turn.answer = await askAssistant(
        ai: ai,
        web: turn.web,
        records: text,
        messages: messages,
      );
      focus = '';
    } on AssistantException catch (e) {
      turn.error = e.message;
    } catch (_) {
      turn.error = '${ai.label} could not be asked. Try again.';
    }
    if (!mounted) return;
    // A question that failed comes back, to send again to either AI.
    if (turn.error.isNotEmpty && question.text.isEmpty) question.text = q;
    setState(() {});
    _toEnd();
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
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = st.car(widget.car.id) ?? widget.car;
    final turns = chat.turns;
    final waiting = turns.any((t) => t.waiting);
    return Scaffold(
      appBar: AppBar(
        title: Text('Assistant · ${car.title}'),
        actions: [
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
                          'records and shows which ones it used. It can\'t '
                          'see photos, only what you wrote on them, and it '
                          'can\'t change anything.',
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
                          _TurnView(car: car, turn: t, onSave: () => _save(t)),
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
                  const Text(
                    'Your question, this chat and the car\'s records go only '
                    'to the one you tap.',
                    style: TextStyle(color: PL.muted, fontSize: 12),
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
  const _TurnView({
    required this.car,
    required this.turn,
    required this.onSave,
  });

  void _open(BuildContext context, BriefRecord r) {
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
                        'take a minute.',
                        style: small,
                      ),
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
                if (a.noWeb)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '${turn.ai.label} could not search the web with your '
                      'key, so it answered without.',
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
