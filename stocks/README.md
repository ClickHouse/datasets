# Stock market data — two collections of US prices gathered by Andy Pavlo

Two collections of US stock prices that Andy Pavlo gathered from the open web for his research on
penny stocks, and then left up because they are hard to find for free anywhere else. One is a long,
thin interday history; the other is a short, dense intraday one.

What makes the interday half unusual is that **the prices are not adjusted for splits or mergers**.
Almost every free price history is — Yahoo's was, which is why he did not use it — and an adjusted
history quietly rewrites its own past every time a company splits. These are the prices as they were
actually quoted on the day, which is the thing you want if you are asking what a share cost at the
time rather than what it would have cost in today's terms.

- Source: <https://www.cs.cmu.edu/~pavlo/datasets/stocks/> and its
  [penny stock page](https://www.cs.cmu.edu/~pavlo/datasets/stocks/pennystocks.html)
- Coverage: daily prices 1970-01-02 to 2006-12-29; intraday quotes 2008 to 2011
- Updates: none. The history tar was last written in February 2008 and the quote zips in 2012, so
  this dataset is static and has no update job
- Collection scripts: <https://github.com/apavlo/stock-collector>
- Asked for in [ClickHouse#29074](https://github.com/ClickHouse/ClickHouse/issues/29074)

## Tables

| Table | Rows | Description |
|---|---|---|
| `stocks_daily` | 14.9 M | one symbol's trading day: `price` (the close), `volume`, `open`, `low`, `high` |
| `stocks_symbols` | 7,084 | the symbols that have a price history here, and the company behind each |
| `stocks_listings` | 17,963 | which of the five US markets a symbol was listed on in January 2008 |
| `stocks_intraday` | 28.4 M | one OTC-BB or Pink Sheet quote: `price`, running `volume`, best `ask` and `bid` |
| `stocks_intraday_symbols` | 38,859 | the companies quoted in each year, and how many quotes the source has for each |

Prices are `Decimal32(3)` — they are published in thousandths of a dollar and a float would not hold
them exactly. `stocks_intraday.time` is `DateTime('America/New_York')`: the source does not say what
zone its timestamps are in, but the quotes start at nine, peak at three and stop at four, which is
the New York session and no other.

## Reading it

```sql
-- what a share of IBM cost, unadjusted, across 37 years
SELECT date, price FROM stocks_daily WHERE symbol = 'IBM' ORDER BY date;

-- the companies behind a symbol, and where it traded
SELECT s.symbol, s.name, groupArray(l.market)
FROM stocks_symbols s LEFT JOIN stocks_listings l USING (symbol)
WHERE s.symbol = 'AAPL' GROUP BY s.symbol, s.name;
```

## What the source gets wrong

Small things, all of them left as they are and documented rather than silently repaired:

- **One row has no date.** `AGN` carries a row dated `0000-00-00`, which parses to 1970-01-01. It is
  kept so the row count still matches the source; the real earliest date in the table is 1970-01-02.
- **412,747 daily rows have no open/low/high** and 664,670 have no volume, recorded as zero. The
  source warns about this for the years before 1972. No price is zero.
- **The record count on the page is two short.** It says 14,910,339; there are 14,910,341, and no
  duplicate `(symbol, date)` pair among them. This was
  [raised in the issue in 2021](https://github.com/ClickHouse/ClickHouse/issues/29074) and never
  resolved.
- **The 2011 intraday total on the page is wrong.** It claims 8,008,406 quotes; the year holds
  6,343,166. The other three years match to the row. The per-symbol counts in each year's
  `symbols.csv` are exact — they agree with the loaded data symbol for symbol — so those are what
  `stocks_intraday_symbols.quotes` holds and what the monitor checks against.
- **The files are not the format the page claims.** It calls the market lists tab-delimited; they are
  comma-separated. Nasdaq and Pink Sheets put a trailing comma on every line. Each history CSV has a
  header comment naming five columns for the six it has, omitting `volume`.
- **One company breaks every file it appears in.** Pennexx Foods' registered name contains quotation
  marks, and the source wraps it in another pair without escaping them, so a strict CSV reader stops
  at that row. The loaders anchor on the fixed-shape fields around the name instead.
- **27 Nasdaq symbols have no company name**, and five symbols in `stocks_symbols` have none either.
  They come through empty rather than shifted.
- Zero-priced intraday quotes appear despite the page saying they were filtered out.

## How it loads

Everything is read where it lies. `clickhouse-local` can glob *inside* an archive, and its `_file`
virtual column carries the member name — which is where the symbol is kept, since the source names a
file per symbol rather than putting a symbol column in the data. So each archive is a single INSERT
over thousands of symbols and the 637 MB the history tar expands to never reaches the disk. The
issue that asked for this dataset ran 7,084 separate inserts to do the same job.

```bash
./stocks/populate/run.sh
```

About 425 MB to download; the download is most of the time it takes.
