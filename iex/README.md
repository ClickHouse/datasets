# IEX — every trade on a US stock exchange, for a decade, nanosecond-stamped

The complete trade tape of the Investors Exchange from December 2016 to today, decoded from the
exchange's own raw multicast capture.

> **Data provided for free by IEX.** By accessing or using IEX Historical Data, you agree to the
> [IEX Historical Data Terms of Use](https://www.iex.io/products/market-data-connectivity/hist-terms).

- Source: [IEX HIST](https://iextrading.com/trading/market-data/) — the TOPS feed, as published
- Coverage: 2016-12-12 to yesterday, 2,491 trading days
- Updates: daily; IEX publishes a day's capture the following morning. **The index API is
  gone** — `iextrading.com/api/1.0/hist` has answered 403 since some time between 2026-10-17
  and 2026-11-14, for every user agent and on `api.iextrading.com` too. The captures it
  indexed are all still public at a URL that is a pure function of the date, so the loader
  falls back to constructing it and asking for a HEAD; see the note in `lib.sh`
- License: free to use **and to redistribute**, with the attribution above

## Tables

| Table | Rows | Description |
|---|---|---|
| `iex_trades` | ~5 billion | one execution: time, symbol, size, price, sale conditions |
| `iex_events` | ~70 million | halts, trading status, auctions, listings — the day's structure |
| `iex_days` | 2,491 | the load ledger: one row per capture, with what it contained |

## Why this one

Exchange market data is almost never free and almost never redistributable. NASDAQ ITCH and NYSE
TAQ are commercial products; the "samples" on their FTP servers exist so a prospective buyer can
test a parser before paying. IEX publishes its **complete** historical data, as the raw packets
its members received, and its terms permit redistribution with attribution.

So this is real tick data — not a sample, not delayed, not aggregated to the minute — at a
resolution that normally costs five figures a year.

```sql
-- 2020-03-16: the Dow fell 13% and the circuit breaker tripped at the open.
SELECT toStartOfMinute(time) AS minute, count() AS trades, sum(size) AS shares,
       round(sum(price * size) / sum(size), 2) AS vwap
FROM datasets.iex_trades
WHERE symbol = 'SPY' AND date = '2020-03-16'
GROUP BY minute ORDER BY minute;
```

More in [`queries/`](queries/): the rise of the odd lot, January 2021 in GameStop, the shape of a
trading day down to the closing auction, and every halt IEX ever published.

## One venue, not the market

IEX executes a low single-digit percentage of US equity volume. This is a **representative sample
of the tape** — the same NMS securities, the same rules, the same hours — but a volume figure
from this table is IEX's volume, not the market's. The consolidated tape is SIP data and is not
free from anybody.

What it is excellent for: market microstructure, the timing and sequencing of executions, trade
size distributions, intraday patterns, and event studies on days when something happened.

## Quotes are counted and not loaded

The TOPS feed carries a quote update every time the best bid or offer changes, and there are
about **twenty-five of them per trade**. Measured, not guessed:

| day | capture | quote updates | trades |
|---|---|---|---|
| 2016-12-12 | 672 MB | 18,029,122 | 756,097 |
| 2020-01-02 | 446 MB | 10,510,402 | 1,375,616 |

The daily capture has grown from 0.67 GB to **14.6 GB** since, and the published history totals
9.6 TB for TOPS alone. Loading every quote would be on the order of **270 billion rows**, which
is more than this collection is going to store for one venue's top of book.

So the parser counts them and does not write them. `iex_days.quote_updates` records the count for
every day, so what was passed over is on the record rather than merely absent — and
`parse.py --quotes` will emit them if you want a window:

```
IEX_FROM=20240101 IEX_TO=20240131 iex/populate/run.sh   # then parse.py --quotes by hand
```

Also not loaded: the DEEP (full depth of book), DPLS and DPLC feeds, another 15 TB between them.

## Two capture formats, because IEX changed one

The 2016 files are classic libpcap (magic `a1b2c3d4`); by 2020 they are **pcapng** (magic
`0a0d0d0a`), a different container entirely — a chain of typed blocks rather than a flat header
and records. The parser reads both, picked by magic number.

This matters more than it sounds. A loader that handled only one would have worked perfectly on
the day it was tested and silently stopped producing rows somewhere in the middle of the
backfill, which looks exactly like a backfill that is still running.

## Three layers to unwrap

There is no library in the standard distribution for any of them, so `parse.py` does all three in
about two hundred lines — the alternative being a dependency trusted with a terabyte:

1. **The capture.** pcap or pcapng, both endiannesses; Ethernet frames, skipping the handful that
   are not IPv4/UDP.
2. **IEX-TP.** A 40-byte header per segment. Note *40*: the channel and session IDs are four
   bytes each, not eight, and getting that wrong makes the struct 44 bytes and every packet "too
   short to unpack".
3. **The messages.** One byte of type, then a fixed layout. Prices are signed 64-bit integers
   with four implied decimals — exact, which is why `price` is `Decimal64(4)` and not a float.

**Retransmissions are deduplicated.** IEX resends segments during the day, so the same stream
offset arrives more than once; taking the packets at face value counts those messages twice. The
parser deduplicates on the offset and `iex_days.duplicate_segments` records how many it dropped,
so the deduplication is visible rather than assumed.

## Unknown message types are kept, not dropped

IEX has added message types over the years and will add more. `iex_events.payload` holds every
non-quote, non-trade message **as published, hex encoded**, with `kind` decoded from the leading
byte. A type the parser has not learned appears as `kind = 'unknown'` with its bytes intact —
worth a look rather than a silent loss.

## Loading

```
iex/populate/run.sh       # 2,491 captures, 9.6 TB down, ~5 billion trades up
```

About two days with four workers. **Disk is the constraint, not bandwidth**: a recent capture is
14 GB gzipped, so each worker deletes its download before parsing and its intermediate files
before returning. Raising `IEX_JOBS` much past four fills the disk faster than ClickHouse drains
it.
