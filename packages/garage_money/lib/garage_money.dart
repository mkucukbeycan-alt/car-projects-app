// Cost maths shared by the Diecast Garage and Car Projects apps. Same rules
// as the Excel workbooks: TCMB efektif alış rates at the payment date, and
// the deposit interest the money would have earned in a TL account.
library;

/// One exchange-rate row: date (YYYY-MM-DD), USD and EUR efektif alış in TL.
class Rate {
  final String date;
  final double usd;
  final double eur;
  const Rate(this.date, this.usd, this.eur);
}

/// Deposit interest used for the "money foregone" figure.
class MoneySettings {
  final double faiz; // yearly deposit interest, e.g. 0.40
  final double stopaj; // withholding tax, e.g. 0.12
  const MoneySettings({this.faiz = .4, this.stopaj = .12});
}

String todayStr([DateTime? now]) {
  final d = now ?? DateTime.now();
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// Days from [from] to [to] (both YYYY-MM-DD), never negative.
int daysBetween(String from, String to) {
  final n = DateTime.parse(to).difference(DateTime.parse(from)).inDays;
  return n < 0 ? 0 : n;
}

const currencies = ['TL', 'USD', 'EUR'];

/// One payment, valued the way the Excel rows are.
class Value {
  final double usd; // at the payment-date rate
  final double eur; // at the payment-date rate
  final double tl; // TL paid (or TL equivalent at the payment date)
  final int days; // days the money has been out
  final double interest; // TL deposit interest foregone
  const Value(this.usd, this.eur, this.tl, this.days, this.interest);

  /// What the money would be worth now had it stayed in a TL deposit.
  double get tlWithInterest => tl + interest;
}

class Money {
  final List<Rate> rates; // sorted by date ascending
  final String today;
  Money(this.rates, {String? today}) : today = today ?? todayStr();

  /// Latest rate on or before [d]; the first rate if [d] is earlier than all.
  Rate? rateAt(String d) {
    if (rates.isEmpty) return null;
    if (d.compareTo(rates.first.date) < 0) return rates.first;
    var lo = 0, hi = rates.length - 1, a = 0;
    while (lo <= hi) {
      final m = (lo + hi) >> 1;
      if (rates[m].date.compareTo(d) <= 0) {
        a = m;
        lo = m + 1;
      } else {
        hi = m - 1;
      }
    }
    return rates[a];
  }

  Rate? get current => rateAt(today);

  static double toUsd(double t, String pb, Rate r) => pb == 'TL'
      ? t / r.usd
      : pb == 'EUR'
      ? t * r.eur / r.usd
      : t;

  static double toEur(double t, String pb, Rate r) => pb == 'TL'
      ? t / r.eur
      : pb == 'USD'
      ? t * r.usd / r.eur
      : t;

  static double toTl(double t, String pb, Rate r) => pb == 'USD'
      ? t * r.usd
      : pb == 'EUR'
      ? t * r.eur
      : t;

  /// [amount] in [pb] converted to [to] at the rate of [date].
  double? convert(double amount, String pb, String to, String date) {
    final r = rateAt(date);
    if (r == null) return null;
    return switch (to) {
      'USD' => toUsd(amount, pb, r),
      'EUR' => toEur(amount, pb, r),
      _ => toTl(amount, pb, r),
    };
  }

  /// Values a payment made on [date]. Interest runs until [until] (a sale
  /// date) or today. Null when there is no date or no rate yet.
  Value? value(
    String date,
    double amount,
    String pb,
    MoneySettings s, {
    String? until,
  }) {
    if (date.isEmpty) return null;
    final r = rateAt(date);
    if (r == null) return null;
    final usd = toUsd(amount, pb, r);
    final tl = usd * r.usd; // Excel: H*F, also for TL rows
    final days = daysBetween(date, until ?? today);
    final base = tl > 0 ? tl : 0.0;
    final interest = base * s.faiz / 365 * days * (1 - s.stopaj);
    return Value(usd, toEur(amount, pb, r), tl, days, interest);
  }
}

/// Running totals of many payments.
class Sum {
  int n = 0;
  double usd = 0, eur = 0, tl = 0, interest = 0;

  void add(Value? v) {
    if (v == null) return;
    n++;
    usd += v.usd;
    eur += v.eur;
    tl += v.tl;
    interest += v.interest;
  }

  double get tlWithInterest => tl + interest;

  /// The total in 'USD' or 'EUR', each at the payment-date rates, or in
  /// 'TL' as paid.
  double inCur(String c) => switch (c) {
    'EUR' => eur,
    'TL' => tl,
    _ => usd,
  };

  /// The USD total in today's TL (what the dollars would buy back).
  double tlOfUsd(Rate? current) => current == null ? 0 : usd * current.usd;
}
