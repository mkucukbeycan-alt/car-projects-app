"""Fetch TCMB monthly average deposit rates (TL, USD, EUR) from EVDS into
web/deposit_rates.json, which the browser version publishes and the app reads
(lib/deposit.dart). Same EVDS calls as the diecast app's job, plus EUR.

Runs in GitHub Actions with the EVDS_API_KEY secret, so the key never goes
into the app.

  EVDS_API_KEY=... python3 tool/fetch_deposit_rates.py [--list]
"""
import datetime as dt
import json
import os
import re
import sys
import urllib.error
import urllib.request

BASE = "https://evds3.tcmb.gov.tr/igmevdsms-dis/"
START_YEAR = 2015
OUT = os.path.join(os.path.dirname(__file__), "..", "web", "deposit_rates.json")


def fetch(series: str, key: str, y0: int, y1: int) -> list:
    url = (
        f"{BASE}series={series}&startDate=01-01-{y0}&endDate=31-12-{y1}"
        "&type=json&frequency=5&aggregationTypes=avg"
    )
    req = urllib.request.Request(url, headers={"key": key, "User-Agent": "mks-garage"})
    with urllib.request.urlopen(req, timeout=60) as r:
        body = r.read().decode("utf-8")
    try:
        return json.loads(body).get("items", [])
    except json.JSONDecodeError:
        sys.exit(f"EVDS did not return JSON (check the key / series):\n{body[:500]}")


def get(path: str, key: str):
    req = urllib.request.Request(BASE + path, headers={"key": key, "User-Agent": "mks-garage"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.loads(r.read().decode("utf-8"))


def list_deposit_series(key: str) -> None:
    """Prints EVDS deposit-rate series codes, to check the codes in use."""
    cats = get("categories/type=json", key)
    for c in cats if isinstance(cats, list) else []:
        name = str(c.get("TOPIC_TITLE_ENG") or "")
        if "INTEREST" not in name.upper():
            continue
        cid = int(c.get("CATEGORY_ID"))
        print(f"# category {cid}: {name}")
        for g in get(f"datagroups/mode=2&code={cid}&type=json", key):
            gname = str(g.get("DATAGROUP_NAME_ENG") or g.get("DATAGROUP_NAME") or "")
            gcode = g.get("DATAGROUP_CODE")
            print(f"## {gcode}: {gname} ({g.get('FREQUENCY_STR', '')})")
            if "DEPOSIT" not in gname.upper():
                continue
            for sr in get(f"serieList/type=json&code={gcode}", key):
                print(f"   {sr.get('SERIE_CODE')}: {sr.get('SERIE_NAME_ENG') or sr.get('SERIE_NAME')}")


def month_key(tarih: str) -> str | None:
    m = re.match(r"^(\d{4})-(\d{1,2})$", tarih) or None
    if m:
        return f"{m[1]}-{int(m[2]):02d}"
    m = re.match(r"^(\d{1,2})-(\d{4})$", tarih)
    if m:
        return f"{m[2]}-{int(m[1]):02d}"
    m = re.match(r"^\d{1,2}-(\d{1,2})-(\d{4})$", tarih)
    if m:
        return f"{m[2]}-{int(m[1]):02d}"
    return None


def series_months(series: str, key: str) -> dict[str, float]:
    col = series.replace(".", "_")
    months: dict[str, float] = {}
    this_year = dt.date.today().year
    for y0 in range(START_YEAR, this_year + 1, 5):
        for it in fetch(series, key, y0, min(y0 + 4, this_year)):
            k = month_key(str(it.get("Tarih", "")))
            v = it.get(col)
            if k and v not in (None, ""):
                months[k] = round(float(v), 4)
    return dict(sorted(months.items()))


def main() -> None:
    codes = {
        "tl": os.environ.get("SERIES") or "TP.TRY.MT02",
        "usd": os.environ.get("SERIES_USD") or "TP.USD.MT02",
        "eur": os.environ.get("SERIES_EUR") or "TP.EUR.MT02",
    }
    key = os.environ.get("EVDS_API_KEY", "").strip()
    if not key:
        sys.exit("EVDS_API_KEY is not set")
    if "--list" in sys.argv:
        try:
            return list_deposit_series(key)
        except urllib.error.HTTPError as e:
            sys.exit(f"list failed: HTTP {e.code} {e.read()[:300]!r}")
    old = {}
    try:
        with open(OUT, encoding="utf-8") as f:
            old = json.load(f)
    except (OSError, ValueError):
        pass
    out = {"source": "TCMB EVDS, monthly average, % per year"}
    for name, series in codes.items():
        try:
            m = series_months(series, key)
        except (SystemExit, Exception) as e:  # keep what we had for this one
            print(f"::warning::{name.upper()} series {series} failed: {e}")
            m = {}
        if m:
            out[name] = {"series": series, "months": m}
            last = max(m)
            print(f"{series}: {len(m)} months, latest {last} = {m[last]}%")
        elif isinstance(old.get(name), dict):
            out[name] = old[name]
    if "tl" not in out:
        sys.exit("No TL deposit rates")
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(out, f, indent=1)
        f.write("\n")


if __name__ == "__main__":
    main()
