// AI support, step 1 (owner 2026-12-17): "Ask an AI" copies a text about
// the car into any AI chat, and "Save an AI answer" brings its CONCLUSION
// back, one line at a time, each saved only when the owner taps Save.
import 'package:flutter/services.dart';
import 'package:garage_money/garage_money.dart' show todayStr;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../ai_brief.dart';
import '../models.dart';
import '../store.dart';
import '../systems.dart';
import '../theme.dart';
import '../widgets.dart';

/// The AI picked last, offered first when an answer is pasted back.
String lastAi = 'ChatGPT';

/// Opens the car facts box for editing.
Future<void> editAiFacts(BuildContext context, Car car) async {
  final c = TextEditingController(text: car.aiFacts);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Car facts for AI'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'A few short lines every AI must know before it answers, one '
              'per line. Make, model, VIN, km and the spec changes are '
              'added by themselves.',
              style: TextStyle(fontSize: 13, color: PL.muted),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('ai-facts'),
              controller: c,
              autofocus: true,
              minLines: 4,
              maxLines: 10,
              decoration: const InputDecoration(
                hintText:
                    'Converted to rear-wheel drive (front drive removed)\n'
                    'Body 1976, engine bay from a 1974',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  if (ok == true && context.mounted) {
    StoreScope.of(context).saveCar({'aiFacts': c.text.trim()}, id: car.id);
  }
}

/// The card at the top of Knowledge: the car facts box and the two AI
/// buttons.
class AiCard extends StatelessWidget {
  final Car car;
  const AiCard({super.key, required this.car});

  @override
  Widget build(BuildContext context) {
    final facts = car.aiFacts.trim();
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.auto_awesome, size: 18, color: PL.yellow),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Car facts for AI',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                TextButton(
                  onPressed: () => editAiFacts(context, car),
                  child: Text(facts.isEmpty ? 'Add' : 'Edit'),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8, bottom: 4),
              child: Text(
                facts.isEmpty
                    ? 'The few things every AI must know, e.g. what was '
                          'changed from the factory. Written once.'
                    : facts,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.35,
                  color: facts.isEmpty ? PL.muted : PL.text,
                ),
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.auto_awesome, size: 18),
                  label: const Text('Ask an AI'),
                  onPressed: () => openPage(context, AskAiPage(car: car)),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.content_paste, size: 18),
                  label: const Text('Save an AI answer'),
                  onPressed: () => openPage(context, SaveAnswerPage(car: car)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class AskAiPage extends StatefulWidget {
  final Car car;

  /// The system to start on; null = the whole car.
  final String? system;

  /// What the chat starts from, e.g. a wishlist line, in plain words.
  final String focus;

  /// Short name of that, shown at the top ("Wishlist: AOS").
  final String from;

  const AskAiPage({
    super.key,
    required this.car,
    this.system,
    this.focus = '',
    this.from = '',
  });
  @override
  State<AskAiPage> createState() => _AskAiPageState();
}

class _AskAiPageState extends State<AskAiPage> {
  late String? system = widget.system;
  final question = TextEditingController();
  var parts = true, spares = true, work = true, plans = true, know = true;
  var prices = false;

  @override
  void dispose() {
    question.dispose();
    super.dispose();
  }

  (String, BriefCounts) _text(Store st, Car car) {
    final data = BriefData(
      system: system,
      build: st.buildOf(car.id),
      items: st.itemsOf(car.id),
      jobs: st.jobsOf(car.id),
      wishes: st.wishOf(car.id),
      maint: st.maintOf(car.id),
      notes: st.notesOf(car.id),
    );
    return (
      aiBrief(
        car: car,
        data: data,
        system: system,
        focus: widget.focus,
        question: question.text,
        parts: BriefParts(
          parts: parts,
          spares: spares,
          work: work,
          plans: plans,
          knowledge: know,
          prices: prices,
        ),
      ),
      data.counts,
    );
  }

  Future<void> _copy(String text, [String? ai]) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (ai != null) lastAi = ai;
    if (!mounted) return;
    snack(
      context,
      ai == null
          ? 'Copied. Paste it as your first message in any AI.'
          : 'Copied. Paste it into $ai.',
    );
    if (ai != null) {
      await launchUrl(
        Uri.parse(aiChats[ai]!),
        mode: LaunchMode.externalApplication,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = st.car(widget.car.id) ?? widget.car;
    final (text, n) = _text(st, car);
    final kb = (text.length / 1024).toStringAsFixed(
      text.length < 10240 ? 1 : 0,
    );
    Widget tick(String t, bool v, ValueChanged<bool> on, String count) =>
        CheckboxListTile(
          dense: true,
          value: v,
          onChanged: (x) => setState(() => on(x ?? false)),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          title: Text(t, style: const TextStyle(fontSize: 14.5)),
          secondary: Text(
            count,
            style: const TextStyle(color: PL.muted, fontSize: 12.5),
          ),
        );
    final about = system ?? 'whole car';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ask an AI'),
        actions: [
          IconButton(
            tooltip: 'See what will be copied',
            icon: const Icon(Icons.visibility_outlined),
            onPressed: () => openPage(context, _PreviewPage(text: text)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome, color: PL.yellow, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${car.title} · ${system ?? 'Whole car'}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              if (widget.from.isNotEmpty)
                Flexible(
                  child: Text(
                    'from ${widget.from}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: PL.muted, fontSize: 12.5),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('ai-question'),
            controller: question,
            minLines: 2,
            maxLines: 6,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Your question',
              hintText: 'Optional: you can also ask in the chat',
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final s in [null, ...systems])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(s ?? 'Whole car'),
                      selected: s == system,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => setState(() => system = s),
                    ),
                  ),
              ],
            ),
          ),
          SectionTitle(
            'What the AI gets',
            trailing: Text(
              '$kb KB of text',
              style: const TextStyle(color: PL.muted, fontSize: 12.5),
            ),
          ),
          const ListTile(
            dense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 4),
            leading: Icon(Icons.check_box, color: PL.muted),
            title: Text(
              'Your rules and the car facts',
              style: TextStyle(fontSize: 14.5),
            ),
            trailing: Text(
              'always',
              style: TextStyle(color: PL.muted, fontSize: 12.5),
            ),
          ),
          tick(
            '${_cap(about)}: on the car, with part numbers',
            parts,
            (v) => parts = v,
            '${n.parts}',
          ),
          tick(
            'Spares and parts in hand',
            spares,
            (v) => spares = v,
            '${n.spares}',
          ),
          tick('Work done', work, (v) => work = v, '${n.work}'),
          tick(
            'Plans: wishlist and maintenance',
            plans,
            (v) => plans = v,
            '${n.plans}',
          ),
          tick(
            'Knowledge: decided, open, rejected',
            know,
            (v) => know = v,
            '${n.knowledge}',
          ),
          tick(
            'Prices and costs',
            prices,
            (v) => prices = v,
            prices ? 'on' : 'off',
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            key: const Key('ai-copy'),
            icon: const Icon(Icons.content_copy),
            label: const Text('Copy for AI'),
            onPressed: () => _copy(text),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final ai in aiChats.keys) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _copy(text, ai),
                    child: Text(ai),
                  ),
                ),
                if (ai != aiChats.keys.last) const SizedBox(width: 8),
              ],
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Copies the text, then opens the AI you pick. Paste it as your '
            'first message, or into your long chat on this topic. When the '
            'AI has answered, bring its CONCLUSION back with "Save an AI '
            'answer" in Knowledge.',
            style: TextStyle(color: PL.muted, fontSize: 12.5, height: 1.4),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.content_paste, size: 18),
              label: const Text('Save an AI answer now'),
              onPressed: () =>
                  openPage(context, SaveAnswerPage(car: car, system: system)),
            ),
          ),
        ],
      ),
    );
  }
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

class _PreviewPage extends StatelessWidget {
  final String text;
  const _PreviewPage({required this.text});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('What will be copied'),
      actions: [
        IconButton(
          tooltip: 'Copy',
          icon: const Icon(Icons.content_copy),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
            if (context.mounted) snack(context, 'Copied.');
          },
        ),
      ],
    ),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: SelectableText(
        text,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 12.5,
          height: 1.45,
        ),
      ),
    ),
  );
}

/// Paste an AI's answer; each line of its CONCLUSION is shown with Save
/// and Skip. Nothing is written until Save is tapped on a line.
class SaveAnswerPage extends StatefulWidget {
  final Car car;
  final String? system;

  /// Text to start with (tests and screenshots).
  final String initial;
  const SaveAnswerPage({
    super.key,
    required this.car,
    this.system,
    this.initial = '',
  });
  @override
  State<SaveAnswerPage> createState() => _SaveAnswerPageState();
}

class _SaveAnswerPageState extends State<SaveAnswerPage> {
  late final answer = TextEditingController(text: widget.initial);
  late String ai = lastAi;
  final other = TextEditingController();
  List<ConclusionLine>? lines;
  final texts = <int, TextEditingController>{};
  final done = <int, String>{}; // index -> 'saved' or 'skipped'

  @override
  void initState() {
    super.initState();
    if (widget.initial.isNotEmpty) _read();
  }

  @override
  void dispose() {
    answer.dispose();
    other.dispose();
    for (final c in texts.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _read() {
    for (final c in texts.values) {
      c.dispose();
    }
    texts.clear();
    done.clear();
    final ls = readConclusion(answer.text);
    for (var i = 0; i < ls.length; i++) {
      texts[i] = TextEditingController(text: ls[i].text);
    }
    setState(() => lines = ls);
  }

  Future<void> _paste() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    final t = d?.text ?? '';
    if (t.trim().isEmpty) {
      if (mounted) {
        snack(context, 'Nothing copied yet. Copy the AI answer first.');
      }
      return;
    }
    answer.text = t;
    _read();
  }

  String get _from => ai == 'Other' ? other.text.trim() : ai;

  void _save(int i) {
    final l = lines![i];
    final t = texts[i]!.text.trim();
    if (t.isEmpty) return snack(context, 'The line is empty.');
    if (_from.isEmpty) return snack(context, 'Say which AI it was.');
    final st = StoreScope.of(context);
    st.saveDoc(
      st.notesRef(widget.car.id),
      conclusionNote(
        l,
        text: t,
        from: _from,
        today: todayStr(),
        system: widget.system,
      ),
    );
    setState(() => done[i] = 'saved');
  }

  @override
  Widget build(BuildContext context) {
    final ls = lines;
    return Scaffold(
      appBar: AppBar(title: const Text('Save an AI answer')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const Text('Which AI said it'),
          const SizedBox(height: 6),
          ChoiceRow(
            [...aiChats.keys, 'Other'],
            ai,
            (v) => setState(() => ai = v),
          ),
          if (ai == 'Other') tf(other, 'Name (e.g. Perplexity, my mechanic)'),
          if (ls == null) ...[
            TextField(
              key: const Key('ai-answer'),
              controller: answer,
              minLines: 5,
              maxLines: 12,
              decoration: const InputDecoration(
                labelText: 'The AI answer',
                hintText:
                    'Paste the end of the chat, with its CONCLUSION block',
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.content_paste),
                  label: const Text('Paste'),
                  onPressed: _paste,
                ),
                const SizedBox(width: 8),
                FilledButton(onPressed: _read, child: const Text('Read it')),
              ],
            ),
          ] else ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    ls.isEmpty
                        ? 'No DECIDED, OPEN or REJECTED lines found.'
                        : 'Nothing is saved until you tap Save on a line.',
                    style: const TextStyle(color: PL.muted, fontSize: 13),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => lines = null),
                  child: const Text('Change text'),
                ),
              ],
            ),
            if (ls.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Ask the AI: "Write the CONCLUSION block now", copy its '
                  'reply and paste it here. Or add a note by hand.',
                  style: TextStyle(fontSize: 13.5, height: 1.4),
                ),
              ),
            for (var i = 0; i < ls.length; i++) _line(i, ls[i]),
          ],
        ],
      ),
    );
  }

  Widget _line(int i, ConclusionLine l) {
    final color = switch (l.kind) {
      'Decided' => PL.green,
      'Open' => PL.yellow,
      _ => const Color(0xFFFF8A80),
    };
    final state = done[i];
    final sys = widget.system ?? systemOf('', texts[i]!.text);
    return Card(
      margin: const EdgeInsets.only(top: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.kind == 'Open' ? 'OPEN QUESTION' : l.kind.toUpperCase(),
              style: TextStyle(
                color: color,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: .5,
              ),
            ),
            const SizedBox(height: 4),
            if (state == null)
              TextField(
                controller: texts[i],
                minLines: 1,
                maxLines: 6,
                style: const TextStyle(fontSize: 14.5, height: 1.35),
                decoration: const InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                ),
              )
            else
              Text(
                texts[i]!.text,
                style: const TextStyle(
                  fontSize: 14.5,
                  height: 1.35,
                  color: PL.muted,
                ),
              ),
            Text(
              l.kind == 'Rejected'
                  ? 'Kept as history, so no AI suggests it again · $sys'
                  : 'Goes to Knowledge · $sys',
              style: const TextStyle(fontSize: 12, color: PL.muted),
            ),
            const SizedBox(height: 6),
            if (state == null)
              Row(
                children: [
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: PL.green,
                      foregroundColor: const Color(0xFF10261A),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => _save(i),
                    child: const Text('Save'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => setState(() => done[i] = 'skipped'),
                    child: const Text('Skip'),
                  ),
                  const SizedBox(width: 8),
                  const Flexible(
                    child: Text(
                      'tap the text to edit it',
                      style: TextStyle(fontSize: 11.5, color: PL.muted),
                    ),
                  ),
                ],
              )
            else
              Row(
                children: [
                  Icon(
                    state == 'saved'
                        ? Icons.check_circle
                        : Icons.remove_circle_outline,
                    size: 18,
                    color: state == 'saved' ? PL.green : PL.muted,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    state == 'saved' ? 'Saved' : 'Skipped',
                    style: const TextStyle(fontSize: 13),
                  ),
                  if (state == 'skipped')
                    TextButton(
                      onPressed: () => setState(() => done.remove(i)),
                      child: const Text('Undo'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
