// AI support, step 1 (owner 2026-12-17): "Ask an AI" copies a text about
// the car into any AI chat, and "Save an AI answer" brings its CONCLUSION
// back, one line at a time, each saved only when the owner taps Save.
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show compute, kIsWeb;
import 'package:flutter/services.dart';
import 'package:garage_money/garage_money.dart' show todayStr;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../ai_brief.dart';
import '../models.dart';
import '../net_photo.dart';
import '../photo_edit.dart' show aiPhotoCopy;
import '../store.dart';
import '../systems.dart';
import '../theme.dart';
import '../widgets.dart';
import 'assistant.dart';

/// The AI picked last, offered first when an answer is pasted back.
String lastAi = 'ChatGPT';

/// The question last copied or sent per car, offered when the answer is
/// pasted back (owner 2026-12-22: keep the question with the answer).
final lastQuestion = <String, String>{};

/// The system last asked under per car (null = the whole car), so lines
/// pasted back land there (owner 2026-12-22: clutch fork lines asked under
/// Transmission were filed under Chassis, guessed from "spring-clip").
final lastSystem = <String, String?>{};

/// Most photos sent in one message (ChatGPT and Gemini take about 10).
const maxAiPhotos = 10;

/// Reads a saved photo's file. Tests replace it.
Future<Uint8List?> Function(String url) aiPhotoBytes = (url) =>
    FirebaseStorage.instance.refFromURL(url).getData(40 * 1024 * 1024);

/// Makes a photo light enough to send (off the screen's thread). Tests
/// replace it.
Future<Uint8List> Function(Uint8List bytes) aiShrink = (b) =>
    compute(aiPhotoCopy, b);

/// Shares text and photos through the phone's share sheet. Tests replace it.
Future<void> Function(String text, List<XFile> files) aiShare = (text, files) =>
    SharePlus.instance.share(
      ShareParams(
        text: text,
        files: files,
        fileNameOverrides: [
          for (var i = 0; i < files.length; i++) 'photo-${i + 1}.jpg',
        ],
        downloadFallbackEnabled: true,
      ),
    );

/// The photos offered on the Ask page: those of [part] first, then part
/// number pictures, then the newest, all within [system] (null = any).
List<CarPhoto> aiPhotoChoices(
  List<CarPhoto> all, {
  String? system,
  String part = '',
}) {
  int rank(CarPhoto p) => part.isNotEmpty && p.items.contains(part)
      ? 0
      : p.partNo.isNotEmpty || p.allRoles.contains('Part number')
      ? 1
      : 2;
  final l = [
    for (final p in all)
      if (system == null ||
          p.inSystem(system) ||
          (part.isNotEmpty && p.items.contains(part)))
        p,
  ];
  l.sort((a, b) {
    final r = rank(a).compareTo(rank(b));
    return r != 0 ? r : b.when.compareTo(a.when);
  });
  return l;
}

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
                  icon: const Icon(Icons.forum_outlined, size: 18),
                  label: const Text('Assistant'),
                  onPressed: () => openPage(context, AssistantPage(car: car)),
                ),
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

  /// The build sheet record asked about: its photos come first, ticked.
  final String part;

  const AskAiPage({
    super.key,
    required this.car,
    this.system,
    this.focus = '',
    this.from = '',
    this.part = '',
  });
  @override
  State<AskAiPage> createState() => _AskAiPageState();
}

class _AskAiPageState extends State<AskAiPage> {
  late String? system = widget.system;
  final question = TextEditingController();
  var parts = true, spares = true, work = true, plans = true, know = true;
  var prices = false;
  var sending = false;

  /// Photos made ready so far while sending.
  var prepared = 0;

  /// Photos ticked to send, in the order ticked.
  late final picked = <String>{
    if (widget.part.isNotEmpty)
      for (final p in StoreScope.of(
        context,
      ).photosOfItem(widget.car.id, widget.part).take(3))
        p.id,
  };

  @override
  void dispose() {
    question.dispose();
    super.dispose();
  }

  List<CarPhoto> _sent(Store st, Car car) {
    final byId = {for (final p in st.photosOf(car.id)) p.id: p};
    return [for (final id in picked) ?byId[id]];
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
      workshop: st.items,
      shelf: st.shelf,
      photos: st.photosOf(car.id),
    );
    return (
      aiBrief(
        car: car,
        data: data,
        system: system,
        sent: _sent(st, car),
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
    lastQuestion[widget.car.id] = question.text.trim();
    lastSystem[widget.car.id] = system;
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

  /// Sends the text with the ticked photos through the share sheet; the
  /// text is copied too, for an AI that takes only the pictures.
  Future<void> _send(String text, List<CarPhoto> photos) async {
    lastQuestion[widget.car.id] = question.text.trim();
    lastSystem[widget.car.id] = system;
    setState(() {
      sending = true;
      prepared = 0;
    });
    await Clipboard.setData(ClipboardData(text: text));
    // Fetched together, made light (about 1600 px, a few hundred KB each)
    // a few at a time, so ten photos share and upload quickly (owner
    // 2026-12-22). The originals in the app stay full size.
    final out = List<XFile?>.filled(photos.length, null);
    Future<void> one(int i) async {
      try {
        final b = await aiPhotoBytes(photos[i].url);
        if (b == null) return;
        final small = await aiShrink(b);
        out[i] = XFile.fromData(
          small,
          mimeType: 'image/jpeg',
          name: 'photo-${i + 1}.jpg',
        );
      } catch (_) {
        // Counted as failed below.
      } finally {
        if (mounted) setState(() => prepared++);
      }
    }

    for (var i = 0; i < photos.length; i += 3) {
      await Future.wait([
        for (var k = i; k < i + 3 && k < photos.length; k++) one(k),
      ]);
    }
    final files = [for (final f in out) ?f];
    final failed = photos.length - files.length;
    if (!mounted) return;
    setState(() => sending = false);
    if (files.isEmpty) {
      snack(
        context,
        kIsWeb
            ? 'The browser could not fetch the photos. Send from the app on '
                  'your phone. The text is copied.'
            : 'The photos could not be fetched. Check the connection. The '
                  'text is copied.',
      );
      return;
    }
    if (failed > 0) {
      snack(
        context,
        '$failed photo(s) could not be fetched; sending the rest.',
      );
    }
    await aiShare(text, files);
  }

  Widget _photos(List<CarPhoto> choices) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SectionTitle(
        'Photos to send',
        trailing: Text(
          '${picked.length} of $maxAiPhotos',
          style: const TextStyle(color: PL.muted, fontSize: 12.5),
        ),
      ),
      if (choices.isEmpty)
        const Text(
          'No photos on this part of the car yet.',
          style: TextStyle(color: PL.muted, fontSize: 13),
        )
      else
        SizedBox(
          height: 92,
          child: ListView(
            key: const Key('ai-photos'),
            scrollDirection: Axis.horizontal,
            children: [
              for (final p in choices.take(60))
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: GestureDetector(
                    onTap: () => setState(() {
                      if (!picked.remove(p.id)) {
                        if (picked.length >= maxAiPhotos) {
                          snack(context, 'Up to $maxAiPhotos photos at once.');
                        } else {
                          picked.add(p.id);
                        }
                      }
                    }),
                    child: Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(
                            width: 88,
                            height: 88,
                            child: NetPhoto(
                              imageUrl: p.thumb.isNotEmpty ? p.thumb : p.url,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        if (p.partNo.isNotEmpty)
                          Positioned(
                            left: 4,
                            bottom: 4,
                            right: 4,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                              color: Colors.black54,
                              child: Text(
                                p.partNo,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 10),
                              ),
                            ),
                          ),
                        Positioned(
                          right: 4,
                          top: 4,
                          child: Icon(
                            picked.contains(p.id)
                                ? Icons.check_circle
                                : Icons.radio_button_unchecked,
                            size: 22,
                            color: picked.contains(p.id)
                                ? PL.purple
                                : Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = st.car(widget.car.id) ?? widget.car;
    final (text, n) = _text(st, car);
    final sent = _sent(st, car);
    final choices = aiPhotoChoices(
      st.photosOf(car.id),
      system: system,
      part: widget.part,
    );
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
          const SizedBox(height: 8),
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              key: const Key('ai-in-app'),
              leading: const Icon(Icons.forum_outlined, color: PL.yellow),
              title: const Text('Ask here in the app'),
              subtitle: const Text(
                'Claude or Gemini answers from the whole car\'s records '
                'and photos. Nothing to copy.',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openPage(
                context,
                AssistantPage(
                  car: car,
                  question: question.text,
                  focus: widget.focus,
                ),
              ),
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
          _photos(choices),
          const SizedBox(height: 14),
          if (sent.isNotEmpty) ...[
            FilledButton.icon(
              key: const Key('ai-send'),
              icon: sending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send),
              label: Text(
                sending
                    ? 'Making photos light: $prepared of ${sent.length}'
                    : 'Send with ${sent.length} photo${sent.length == 1 ? '' : 's'}',
              ),
              onPressed: sending ? null : () => _send(text, sent),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 6, 4, 10),
              child: Text(
                'Opens the share list: pick ChatGPT or Gemini. The text is '
                'copied too; paste it if the AI shows only the photos. The '
                'buttons below send the text without photos.',
                style: TextStyle(color: PL.muted, fontSize: 12.5, height: 1.4),
              ),
            ),
          ],
          (sent.isEmpty ? FilledButton.icon : OutlinedButton.icon)(
            key: const Key('ai-copy'),
            icon: const Icon(Icons.content_copy),
            label: Text(sent.isEmpty ? 'Copy for AI' : 'Copy text only'),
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
              onPressed: () => openPage(
                context,
                SaveAnswerPage(
                  car: car,
                  system: system,
                  question: question.text,
                ),
              ),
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

  /// What was asked; null = the question last copied for this car.
  final String? question;
  const SaveAnswerPage({
    super.key,
    required this.car,
    this.system,
    this.initial = '',
    this.question,
  });
  @override
  State<SaveAnswerPage> createState() => _SaveAnswerPageState();
}

class _SaveAnswerPageState extends State<SaveAnswerPage> {
  late final answer = TextEditingController(text: widget.initial);
  late final question = TextEditingController(
    text: widget.question ?? lastQuestion[widget.car.id] ?? '',
  );
  late String ai = lastAi;

  /// The system for every line: the one asked under, else one guessed
  /// from the question; null = guessed line by line.
  late String? system =
      widget.system ??
      lastSystem[widget.car.id] ??
      switch (systemOf('', question.text)) {
        'General' => null,
        final g => g,
      };

  /// A different system picked for one line.
  final lineSystem = <int, String>{};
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
    question.dispose();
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

  String _systemOf(int i) =>
      lineSystem[i] ?? system ?? systemOf('', texts[i]!.text);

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
        system: _systemOf(i),
        question: question.text,
        answer: answer.text,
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
              key: const Key('ai-asked'),
              controller: question,
              minLines: 1,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'What you asked (optional)',
                hintText: 'Kept with the saved lines',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('ai-answer'),
              controller: answer,
              minLines: 5,
              maxLines: 12,
              decoration: const InputDecoration(
                labelText: 'The AI answer',
                hintText:
                    'Paste the whole answer, or only its CONCLUSION. The '
                    'whole text is kept with the lines you save.',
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
            if (ls.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                system == null
                    ? 'System: guessed for each line. Pick one for all:'
                    : 'System for these lines:',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 40,
                child: ListView(
                  key: const Key('ai-systems'),
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final x in systems)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(x),
                          selected: system == x,
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) => setState(() {
                            system = system == x ? null : x;
                            lineSystem.clear();
                          }),
                        ),
                      ),
                  ],
                ),
              ),
            ],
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
    final sys = _systemOf(i);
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
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  l.kind == 'Rejected'
                      ? 'Kept as history, so no AI suggests it again · '
                      : 'Goes to Knowledge · ',
                  style: const TextStyle(fontSize: 12, color: PL.muted),
                ),
                if (state != null)
                  Text(
                    sys,
                    style: const TextStyle(fontSize: 12, color: PL.muted),
                  )
                else
                  PopupMenuButton<String>(
                    key: Key('ai-line-system-$i'),
                    tooltip: 'Change the system',
                    initialValue: sys,
                    onSelected: (v) => setState(() => lineSystem[i] = v),
                    itemBuilder: (_) => [
                      for (final x in systems)
                        PopupMenuItem(value: x, child: Text(x)),
                    ],
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            sys,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: PL.purple,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Icon(
                            Icons.arrow_drop_down,
                            size: 18,
                            color: PL.purple,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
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

/// On a note saved from an AI chat: what was asked and the whole reply,
/// to read again (owner 2026-12-22).
class AiChatCard extends StatelessWidget {
  final NoteEntry note;
  const AiChatCard({super.key, required this.note});

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: ExpansionTile(
      key: const Key('ai-chat'),
      leading: const Icon(Icons.forum_outlined),
      title: Text(
        note.from.isEmpty ? 'From an AI chat' : 'From a chat with ${note.from}',
      ),
      subtitle: note.question.isEmpty
          ? null
          : Text(note.question, maxLines: 2, overflow: TextOverflow.ellipsis),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (note.question.isNotEmpty) ...[
          const Text(
            'WHAT YOU ASKED',
            style: TextStyle(fontSize: 11.5, color: PL.muted),
          ),
          const SizedBox(height: 4),
          SelectableText(note.question),
          const SizedBox(height: 12),
        ],
        if (note.answer.isNotEmpty) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  note.isChat ? 'THE WHOLE CHAT' : 'THE WHOLE ANSWER',
                  style: const TextStyle(fontSize: 11.5, color: PL.muted),
                ),
              ),
              TextButton.icon(
                icon: const Icon(Icons.content_copy, size: 16),
                label: const Text('Copy'),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: note.answer));
                  if (context.mounted) snack(context, 'Copied.');
                },
              ),
            ],
          ),
          SelectableText(
            note.answer,
            style: const TextStyle(fontSize: 13.5, height: 1.4),
          ),
        ],
      ],
    ),
  );
}
