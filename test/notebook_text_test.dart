import 'package:carprojects/models.dart';
import 'package:carprojects/notebook_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('notebook text puts open items first and changes last', () {
    final car = Car('c1', {'name': '997'});
    final t = notebookText(car, [
      NoteEntry('a', {
        'kind': 'Change',
        'title': 'AOS fitted',
        'tarih': '2026-12-06',
        'status': 'Settled',
      }),
      NoteEntry('b', {
        'kind': 'Question',
        'title': 'Spacer width?',
        'status': 'Open',
        'group': 'Wheels',
      }),
      NoteEntry('c', {
        'kind': 'Decision',
        'title': 'Sekurit windscreen',
        'why': 'OEM',
        'status': 'Settled',
        'from': 'ChatGPT',
      }),
    ], today: '2026-12-06');
    expect(t, contains('## Open (1)'));
    expect(t, contains('- Wheels: Spacer width?'));
    expect(t, contains('Why: OEM. From ChatGPT'));
    expect(t.indexOf('## Open'), lessThan(t.indexOf('## Decisions')));
    expect(
      t.indexOf('## Decisions'),
      lessThan(t.indexOf('## History of changes')),
    );
  });
}
