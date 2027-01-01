// "See what is sent" (owner 2027-01-01): the exact text a question would
// send, before anything leaves the phone. It is made by the same code that
// sends it. Opening this page sends nothing.
import 'package:material_ui/material_ui.dart';

import '../assistant.dart';
import '../models.dart' show CarDoc, CarPhoto;
import '../privacy.dart' show amountGone, withoutAmounts;
import '../theme.dart';

/// Everything one question sends.
class Outgoing {
  final Turn turn;
  final List<Map<String, String>> messages;
  final Map<String, String> photos, documents; // record number -> address
  final List<int> attached;
  const Outgoing({
    required this.turn,
    required this.messages,
    required this.photos,
    required this.attached,
    required this.documents,
  });
}

class SentPreview extends StatefulWidget {
  final Outgoing Function(Ai) make;
  const SentPreview({super.key, required this.make});
  @override
  State<SentPreview> createState() => _SentPreviewState();
}

class _SentPreviewState extends State<SentPreview> {
  var ai = Ai.values.first;

  @override
  Widget build(BuildContext context) {
    final o = widget.make(ai);
    final t = o.turn;
    final earlier = o.messages.sublist(0, o.messages.length - 1);
    final all = [t.recordsText, for (final m in o.messages) m['text']!];
    final gone = all.fold(
      // The first lines explain the mark once; that one is not an amount.
      t.prices ? 0 : -1,
      (n, s) => n + amountGone.allMatches(s).length,
    );
    final words = all.fold(0, (n, s) => n + s.length) ~/ 4000;
    // Amounts this AI was told, or wrote itself, without the prices.
    final known =
        !t.prices &&
        earlier.any((m) => withoutAmounts(m['text']!) != m['text']);
    int listed<T>() => t.records.where((r) => r.source is T).length;
    final lines = [
      'YOUR QUESTION',
      t.sent.trim().isEmpty ? '(nothing written yet)' : t.sent,
      if (earlier.isNotEmpty) ...[
        '',
        'EARLIER IN THIS CHAT',
        for (final m in earlier)
          '${m['role'] == 'user' ? 'You' : 'Answer'}: ${m['text']}',
      ],
      '',
      ...t.recordsText.split('\n'),
    ];
    Widget row(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text('• $text', style: const TextStyle(height: 1.35)),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('What is sent')),
      body: SafeArea(
        child: ListView.builder(
          padding: const EdgeInsets.all(14),
          itemCount: lines.length + 1,
          itemBuilder: (context, i) => i > 0
              ? Text(
                  lines[i - 1],
                  style: const TextStyle(fontSize: 12.5, height: 1.45),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Nothing is sent from this page.',
                      style: TextStyle(color: PL.muted),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final x in Ai.values)
                          ChoiceChip(
                            key: Key('preview-${x.name}'),
                            label: Text('If you ask ${x.label}'),
                            selected: x == ai,
                            onSelected: (_) => setState(() => ai = x),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    row(
                      t.prices
                          ? 'Prices: sent'
                          : gone > 0
                          ? 'Prices: not sent. $gone amount'
                                '${gone == 1 ? '' : 's'} taken out of notes '
                                'and earlier answers'
                          : 'Prices: not sent. No amounts to take out',
                    ),
                    if (known)
                      row(
                        'Amounts ${ai.label} already read or wrote in this '
                        'chat stay in it',
                      ),
                    if (!t.prices)
                      row(
                        'An amount without a currency or a word like "paid" '
                        'is not recognised, and a photo can show a price',
                      ),
                    row(
                      '${t.records.length} records, '
                      '${words == 0 ? 'under 1k' : 'about ${words}k'} tokens',
                    ),
                    if (earlier.isNotEmpty)
                      row(
                        '${earlier.length ~/ 2} earlier question'
                        '${earlier.length == 2 ? '' : 's'} with the answers',
                      ),
                    row(
                      'Photos: ${o.attached.length} picked by you; it can '
                      'open others among the ${o.photos.length} available '
                      '(${listed<CarPhoto>()} listed)',
                    ),
                    row(
                      'Documents: it can open pages of ${o.documents.length} '
                      '(${listed<CarDoc>()} listed)',
                    ),
                    const Divider(height: 24),
                  ],
                ),
        ),
      ),
    );
  }
}
