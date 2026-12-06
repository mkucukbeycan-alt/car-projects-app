# garage_money

The money rules both apps use, in plain Dart with no Flutter or Firebase
dependency, so the diecast app can depend on the same code later
(`garage_money: {git: {url: ..., path: packages/garage_money}}`).

- **Rates**: TCMB efektif alış for USD and EUR. A payment uses the latest rate
  on or before its date, like Excel's `VLOOKUP(date, Kur, col, TRUE)`.
- **Conversion**: TL → `t / usd`, EUR → `t * eur / usd`, USD as is.
- **Deposit interest foregone**: `TL at payment × faiz / 365 × days × (1 − stopaj)`,
  days running to today, or to the sale date once sold.
