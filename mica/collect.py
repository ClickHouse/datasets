#!/usr/bin/env python3
"""Collects market data of crypto exchanges authorised under MiCA. Today that is Bitstamp.

    collect.py markets <out.tsv>
    collect.py trades  <last.tsv> <out.tsv>
    collect.py candles <state directory> <out directory>

trades: Bitstamp serves the last 24 hours of a market. <last.tsv> holds "market<TAB>last trade id";
only later trades are written.

candles: one-minute prices. <state>/<market> holds the time up to which a market is loaded; without
it the market starts at its first trade. Every market advances by at most MICA_PAGES requests of a
thousand minutes. Writes <out>/<market>.tsv, and the new position to <out>/<market>.state, which the
caller moves to <state> once the rows are in the table. Prints the number of markets with more to do.

Bitstamp allows 10,000 requests in 10 minutes. MICA_RATE (default 8 per second) stays at half of it.
"""
import concurrent.futures, json, os, re, sys, threading, time, urllib.error, urllib.request

API = "https://www.bitstamp.net/api/v2"
UA = {"User-Agent": "Mozilla/5.0 (compatible; datasets-collector/1.0)"}
RATE = float(os.environ.get("MICA_RATE", "8"))
PAGES = int(os.environ.get("MICA_PAGES", "100"))
ONLY = set(filter(None, os.environ.get("MICA_ONLY", "").split(",")))
FIRST_DAY = 1313625600  # 2011-08-18, the first trade on Bitstamp
DAY = 86400
SIDE = {"0": "buy", "1": "sell"}
lock, next_slot, failures = threading.Lock(), [0.0], []


def get(path):
    """The parsed answer. Raises if the source keeps refusing."""
    for attempt in range(5):
        with lock:
            at = max(time.monotonic(), next_slot[0])
            next_slot[0] = at + 1 / RATE
        time.sleep(max(0, at - time.monotonic()))
        try:
            with urllib.request.urlopen(urllib.request.Request(f"{API}/{path}", headers=UA), timeout=60) as r:
                return json.load(r)
        except (OSError, ValueError) as e:
            error = e
            if isinstance(e, urllib.error.HTTPError) and e.code in (400, 404):
                break
        time.sleep(5 * (attempt + 1))
    raise RuntimeError(f"{path}: {error}")


def markets():
    found = get("markets/")
    if len(found) < 50:
        raise SystemExit(f"only {len(found)} markets listed")
    return [m for m in found if not ONLY or m["market_symbol"] in ONLY]


def candles(market, step, start):
    """A window of a thousand steps from start, whether or not the market traded in it."""
    rows = get(f"ohlc/{market}/?step={step}&limit=1000&start={start}")["data"]["ohlc"]
    return [r for r in rows if start <= int(r["timestamp"]) < start + 1000 * step]


def each_market(work):
    def guarded(market):
        try:
            return work(market)
        except Exception as e:
            failures.append(f"{market}: {e}")
            return None
    names = [m["market_symbol"] for m in markets()]
    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        results = list(pool.map(guarded, names))
    for f in failures[:5]:
        print("failed: " + f, file=sys.stderr)
    print(f"{len(names)} markets, {len(failures)} failed", file=sys.stderr)
    return results


def write_markets(path):
    with open(path, "w") as f:
        for m in markets():
            row = [m["market_symbol"], m["name"], m["base_currency"], m["counter_currency"], m["market_type"],
                   m["trading"], m["description"]]
            f.write("\t".join(re.sub(r"[\t\n\\]", " ", str(v)) for v in row) + "\n")


def write_trades(last_path, out_path):
    with open(last_path) as f:
        last = {m: int(i) for m, i in (line.split() for line in f)}
    with open(out_path, "w") as out:
        def work(market):
            rows = [t for t in get(f"transactions/{market}/?time=day") if int(t["tid"]) > last.get(market, 0)]
            text = "".join(f"{market}\t{t['date']}\t{t['tid']}\t{t['price']}\t{t['amount']}\t{SIDE[t['type']]}\n" for t in rows)
            with lock:
                out.write(text)
        each_market(work)


def write_candles(state, out):
    # Only minutes that are over, with some time for the source to settle.
    end = (int(time.time()) - 120) // 60 * 60

    def work(market):
        try:
            with open(f"{state}/{market}") as f:
                position = int(f.read())
        except FileNotFoundError:
            position = FIRST_DAY
        # The days with trades, from the daily candles: the minutes of the other days are not asked for.
        days, day = [], position // DAY * DAY
        while day < end:
            days += [int(r["timestamp"]) for r in candles(market, DAY, day) if float(r["volume"]) > 0]
            day += 1000 * DAY
        pages, more = 0, False
        with open(f"{out}/{market}.tsv", "w") as f:
            for day in sorted(days):
                while position < min(day + DAY, end):
                    position = max(position, day)
                    if pages >= PAGES:
                        more = True
                        break
                    pages += 1
                    for r in candles(market, 60, position):
                        if float(r["volume"]) > 0 and int(r["timestamp"]) < end:
                            f.write("\t".join([market] + [r[k] for k in ("timestamp", "open", "high", "low", "close", "volume")]) + "\n")
                    position = min(position + 60000, end)
                if more:
                    break
        with open(f"{out}/{market}.state", "w") as f:
            f.write(str(position if more else end))
        return more

    print(sum(bool(r) for r in each_market(work)))


mode, args = sys.argv[1], sys.argv[2:]
{"markets": write_markets, "trades": write_trades, "candles": write_candles}[mode](*args)
sys.exit(1 if len(failures) > 5 else 0)
