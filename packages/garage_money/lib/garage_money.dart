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

/// True for a full, real calendar date written YYYY-MM-DD, the only form
/// the money maths uses. Partial dates ("2025", "2025-05") are fine in
/// notes and records but cannot be valued (audit DEF-02).
bool isDay(String s) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) return false;
  final d = DateTime.tryParse(s);
  return d != null && todayStr(d) == s; // rejects e.g. 2025-02-30
}

/// Days from [from] to [to] (both YYYY-MM-DD), never negative; 0 when
/// either is not a valid date.
int daysBetween(String from, String to) {
  if (!isDay(from) || !isDay(to)) return 0;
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
  final double interestUsd; // USD deposit interest foregone, in USD
  final double interestEur; // EUR deposit interest foregone, in EUR
  const Value(
    this.usd,
    this.eur,
    this.tl,
    this.days,
    this.interest, [
    this.interestUsd = 0,
    this.interestEur = 0,
  ]);

  /// What the money would be worth now had it stayed in a TL deposit.
  double get tlWithInterest => tl + interest;

  /// The amount in 'USD' or 'EUR' at the payment-date rate, or in 'TL' as
  /// paid (same rule as [Sum.inCur]).
  double inCur(String c) => switch (c) {
    'EUR' => eur,
    'TL' => tl,
    _ => usd,
  };

  /// Deposit interest foregone in a deposit of currency [c].
  double interestIn(String c) => switch (c) {
    'EUR' => interestEur,
    'TL' => interest,
    _ => interestUsd,
  };
}

/// TCMB monthly average deposit rates (EVDS), 'YYYY-MM' -> yearly rate as
/// a fraction (0.42), for TL, USD and EUR deposits. Same rule as the
/// diecast app: each month earns its own rate, compounded monthly.
class DepositRates {
  final Map<String, double> tl, usd, eur;
  final String tlSeries, usdSeries, eurSeries;
  const DepositRates({
    this.tl = const {},
    this.usd = const {},
    this.eur = const {},
    this.tlSeries = '',
    this.usdSeries = '',
    this.eurSeries = '',
  });

  static const none = DepositRates();
  bool get isEmpty => tl.isEmpty && usd.isEmpty && eur.isEmpty;

  /// The latest month any of the three has ('' when none).
  String get latest {
    final all = [...tl.keys, ...usd.keys, ...eur.keys]..sort();
    return all.isEmpty ? '' : all.last;
  }

  /// Net deposit gain per 1 unit from [from] to [to] (YYYY-MM-DD) at the
  /// monthly rates in [monthly]: at each month end the balance, with that
  /// month's interest after [stopaj], rolls into the next month at the
  /// next month's rate. A month with no figure yet uses the latest earlier
  /// month (the first month for dates before the data starts). 0 when
  /// [monthly] is empty.
  static double growth(
    Map<String, double> monthly,
    double stopaj,
    String from,
    String to,
  ) {
    if (monthly.isEmpty || !isDay(from) || !isDay(to)) return 0;
    var cur = DateTime.utc(
      int.parse(from.substring(0, 4)),
      int.parse(from.substring(5, 7)),
      int.parse(from.substring(8, 10)),
    );
    final end = DateTime.utc(
      int.parse(to.substring(0, 4)),
      int.parse(to.substring(5, 7)),
      int.parse(to.substring(8, 10)),
    );
    if (!end.isAfter(cur)) return 0;
    final keys = monthly.keys.toList()..sort();
    double rateFor(String ym) {
      final r = monthly[ym];
      if (r != null) return r;
      var best = keys.first;
      for (final k in keys) {
        if (k.compareTo(ym) <= 0) best = k;
      }
      return monthly[best]!;
    }

    var bal = 1.0;
    while (cur.isBefore(end)) {
      final next = DateTime.utc(cur.year, cur.month + 1, 1);
      final segEnd = next.isBefore(end) ? next : end;
      final ym = '${cur.year}-${cur.month.toString().padLeft(2, '0')}';
      final days = segEnd.difference(cur).inDays;
      bal *= 1 + rateFor(ym) * days / 365 * (1 - stopaj);
      cur = segEnd;
    }
    return bal - 1;
  }
}

class Money {
  final List<Rate> rates; // sorted by date ascending
  final String today;

  /// TCMB monthly deposit rates; when TL rates are present they replace
  /// the fixed yearly interest of [MoneySettings.faiz].
  final DepositRates deposit;
  Money(this.rates, {String? today, this.deposit = DepositRates.none})
    : today = today ?? todayStr();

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
  /// date) or today; an [until] that is not a valid date counts as today.
  /// Null when there is no valid date or no rate yet: callers count those
  /// apart (see [isDay]) so they never vanish from view.
  Value? value(
    String date,
    double amount,
    String pb,
    MoneySettings s, {
    String? until,
  }) {
    if (!isDay(date)) return null;
    final r = rateAt(date);
    if (r == null) return null;
    final usd = toUsd(amount, pb, r);
    final tl = usd * r.usd; // Excel: H*F, also for TL rows
    final end = until != null && isDay(until) ? until : today;
    final days = daysBetween(date, end);
    final eur = toEur(amount, pb, r);
    final base = tl > 0 ? tl : 0.0;
    // TL deposit: TCMB monthly rates when known, else the fixed yearly
    // rate as in the Excel sheet (simple interest).
    final interest = deposit.tl.isEmpty
        ? base * s.faiz / 365 * days * (1 - s.stopaj)
        : base * DepositRates.growth(deposit.tl, s.stopaj, date, end);
    final interestUsd = usd > 0
        ? usd * DepositRates.growth(deposit.usd, s.stopaj, date, end)
        : 0.0;
    final interestEur = eur > 0
        ? eur * DepositRates.growth(deposit.eur, s.stopaj, date, end)
        : 0.0;
    return Value(usd, eur, tl, days, interest, interestUsd, interestEur);
  }
}

/// Running totals of many payments.
class Sum {
  int n = 0;
  double usd = 0, eur = 0, tl = 0, interest = 0;
  double interestUsd = 0, interestEur = 0;

  void add(Value? v) {
    if (v == null) return;
    n++;
    usd += v.usd;
    eur += v.eur;
    tl += v.tl;
    interest += v.interest;
    interestUsd += v.interestUsd;
    interestEur += v.interestEur;
  }

  double get tlWithInterest => tl + interest;

  /// Deposit interest foregone in a deposit of currency [c].
  double interestIn(String c) => switch (c) {
    'EUR' => interestEur,
    'TL' => interest,
    _ => interestUsd,
  };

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
