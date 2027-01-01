// One page of a stored manual, as an answer of the assistant names it. The
// server part draws the page, so it opens at the right place on the phone
// too, where a PDF can only be opened at its start.
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../assistant.dart' show documentPage;
import '../models.dart';
import '../theme.dart';
import 'docs.dart' show openDoc;

class DocumentPageView extends StatefulWidget {
  final CarDoc doc;
  final int page;
  const DocumentPageView({super.key, required this.doc, required this.page});
  @override
  State<DocumentPageView> createState() => _DocumentPageViewState();
}

class _DocumentPageViewState extends State<DocumentPageView> {
  late int page = widget.page;
  late Future<(Uint8List, int)> shown = documentPage(widget.doc.url, page);
  int? count;

  void _go(int to) => setState(() {
    page = to;
    shown = documentPage(widget.doc.url, to);
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.doc.name),
      actions: [
        IconButton(
          tooltip: 'Open the whole document',
          icon: const Icon(Icons.open_in_new),
          onPressed: () => openDoc(context, widget.doc),
        ),
      ],
    ),
    body: FutureBuilder(
      future: shown,
      builder: (context, s) {
        if (s.hasData) count = s.data!.$2;
        final busy = s.connectionState != ConnectionState.done;
        return Column(
          children: [
            Expanded(
              child: Center(
                child: busy
                    ? const CircularProgressIndicator()
                    : s.hasError
                    ? const Padding(
                        padding: EdgeInsets.all(28),
                        child: Text(
                          'This page could not be opened. Try again, or open '
                          'the whole document.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: PL.orange),
                        ),
                      )
                    : InteractiveViewer(
                        maxScale: 8,
                        child: Image.memory(s.data!.$1, fit: BoxFit.contain),
                      ),
              ),
            ),
            SafeArea(
              top: false,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Previous page',
                    icon: const Icon(Icons.chevron_left),
                    onPressed: busy || page <= 1 ? null : () => _go(page - 1),
                  ),
                  Text('File page $page${count == null ? '' : ' of $count'}'),
                  IconButton(
                    tooltip: 'Next page',
                    icon: const Icon(Icons.chevron_right),
                    onPressed: busy || page >= (count ?? page)
                        ? null
                        : () => _go(page + 1),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}
