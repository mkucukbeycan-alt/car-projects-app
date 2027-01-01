// Amounts of money written in free text, taken out before an AI sees it
// (owner 2027-01-01), without taking other numbers along.
import 'package:carprojects/privacy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const x = amountGone;
  const gone = {
    'Bought for 1.250,50 TL at the shop': 'Bought for $x at the shop',
    'EUR 45 each': '$x each',
    'kit €45.90, post \$12': 'kit $x, post $x',
    '100-120 EUR': x,
    '100 TL to 120 TL': '$x to $x',
    '2x120 EUR': '2x$x',
    '12 bin lira': x,
    '12k TL': x,
    '1 000 TL': x,
    '5000 TL\'ye aldım': '$x\'ye aldım',
    '300 liraya aldım': '$x aldım',
    '200 dolara': x,
    'US\$ 1,299.00 new': '$x new',
    'TL 5.000': x,
    '₺750': x,
    '(450TL)': '($x)',
    'paid 450 in cash': 'paid $x in cash',
    'Price: 1,200': 'Price: $x',
    'cost about 300.': 'cost about $x.',
    'fiyatı 3500': 'fiyatı $x',
    '3500 ödedim': '$x ödedim',
  };
  for (final e in gone.entries) {
    test('taken out: ${e.key}', () => expect(withoutAmounts(e.key), e.value));
  }

  for (final s in [
    'no. 997 107 038 00, torque 10 Nm, M6 x 25',
    'tyre 205/55 R16 TL on both sides',
    'coolant TL 774 G, 5 l',
    'Paid on 12.05.2024, job 2024-05-01',
    'paid 12 Mar 2024',
    'European 2008 headlights, 5 pcs',
    'try 2 bolts, page 5',
    '95,000 km on 09.07.2026 [R12]',
    'The cost is in the other list',
    'Ends in 120\nEUR list',
  ]) {
    test('left alone: $s', () => expect(withoutAmounts(s), s));
  }
}
