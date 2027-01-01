// Financial privacy (redesign §4, board 2026-12-08): ONE definition of what
// is private money information. Every consumer that shows, searches,
// exports or hands records on (search, knowledge export, presentation,
// a future AI context) asks this file instead of keeping its own list.
// Private money is shown only where the owner works with it (Finances,
// cost and budget editors) or when he asks for it explicitly.

/// Collections that are private as a whole.
const privateCollections = {'costs', 'budget', 'gcosts'};

/// Search result groups that come from private collections.
const privateSearchGroups = {'Costs', 'Budget', 'Garage running costs'};

/// Amount fields on records that are otherwise not private.
const privateFields = <String, Set<String>>{
  'car': {'faiz', 'stopaj', 'margin', 'saleTutar', 'salePb', 'xlSettings'},
  'inventory': {'unitCost', 'pb'},
  'parts': {'tutar', 'pb', 'price'},
};

/// Fields inside each job line that carry money.
const privateJobLineFields = {'tutar', 'pb', 'shares'};

bool isPrivateCollection(String col) => privateCollections.contains(col);

/// [data] of a record in collection [col] without its private money
/// fields. Links to costs stay, as ids only (they say that a cost exists,
/// not what it was).
Map<String, dynamic> withoutPrivate(String col, Map<String, dynamic> data) {
  final drop = privateFields[col] ?? const <String>{};
  final out = <String, dynamic>{
    for (final e in data.entries)
      if (!drop.contains(e.key)) e.key: e.value,
  };
  // Shelf uses: the charge to a car is money (v0.24.4).
  if (col == 'shelf' && out['uses'] is List) {
    out['uses'] = [
      for (final u in out['uses'] as List)
        if (u is Map)
          {
            for (final e in u.entries)
              if (e.key != 'charge') e.key: e.value,
          }
        else
          u,
    ];
  }
  if (col == 'jobs' && out['lines'] is List) {
    out['lines'] = [
      for (final l in out['lines'] as List)
        if (l is Map)
          {
            for (final e in l.entries)
              if (!privateJobLineFields.contains(e.key)) e.key: e.value,
          }
        else
          l,
    ];
  }
  return out;
}

// ---------------- amounts inside free text ----------------

/// Stands where an amount was in a text handed to an AI.
const amountGone = '(amount left out)';

const _sp = r'[ \t\u00a0\u202f]*';
const _n =
    r'(?:\d{1,3}(?:[., \u00a0\u202f]\d{3})+(?:[.,]\d{1,2})?|\d+(?:[.,]\d+)?)';
const _k = '(?:$_sp(?:[kK]|bin|BIN|Bin)\\b)?';
const _range = '$_n$_k(?:$_sp(?:-|–|/|to)$_sp$_n$_k)?';
const _letter = 'A-Za-zığüşöçİĞÜŞÖÇ';

/// "1.250 TL", "45,50 €", "100-120 EUR", "12 bin lira", "2x120 EUR". A
/// number that is part of a word ("R16 TL" on a tyre) is not an amount.
final _before = RegExp(
  '(?<![A-WYZa-wyzığüşöçİĞÜŞÖÇ0-9]|\\d[.,])$_range$_sp'
  r'(?:US\$|[$€£₺]|(?:TL|tl|Tl|TRY|USD|usd|Usd|EUR|eur|Eur|GBP|gbp|'
  r'[Ee]uros?|EUROS?|[Ee]uroya|[Dd]ollars?|[Ll]ira[a-zığ]{0,4}|'
  '[Dd]olar[a-zığ]{0,4}|[Aa]vro[a-zığ]{0,4})(?![${_letter}0-9]))',
);

/// "€45", "US$ 120", "EUR 45", "TL 5.000". "TL 774" is left alone: it is
/// also how coolant standards are written.
final _after = RegExp(
  '(?:(?:US)?[\$€£₺]$_sp$_range|'
  '(?<![$_letter])(?:TRY|USD|usd|EUR|eur|GBP|gbp)[:.]?$_sp$_range|'
  '(?<![$_letter])TL[:.]?$_sp(?:\\d{1,3}(?:[.,]\\d{3})+(?:[.,]\\d{1,2})?|'
  '\\d{4,}(?:[.,]\\d+)?))(?![$_letter])',
);

const _notDate =
    r'(?![\w\-]|[.,]\d|[ \t]*(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec))';

/// "paid 450", "price: 1,200", "fiyatı 3500": no currency, but said to be
/// money. The word stays, the number goes.
final _said = RegExp(
  '((?<![$_letter])(?:paid|prices?|priced|costs?|cost me|fiyat[a-zıi]*|'
  'tutar[a-zıi]*|ücret[a-zıi]*)[ \\t:=]*'
  '(?:(?:was|is|of|at|about|around|only|just)[ \\t]+)*~?)'
  '(?:\\d{1,3}(?:[.,]\\d{3})+|\\d{2,7})(?:[.,]\\d{1,2})?$_notDate',
  caseSensitive: false,
);
final _paidTr = RegExp(
  '(?<![$_letter\\d]|\\d[.,])$_n(?=$_sp(?:ödedim|ödedik|ödendi|verdim))',
);

/// [text] without the amounts of money written in it (owner 2027-01-01:
/// notes and earlier answers can name prices too). What is money is told
/// by its currency or by a word such as "paid"; a bare number can't be.
String withoutAmounts(String text) => text
    .replaceAll(_before, amountGone)
    .replaceAll(_after, amountGone)
    .replaceAllMapped(_said, (m) => '${m[1]}$amountGone')
    .replaceAll(_paidTr, amountGone);
