# MiCA — prices on a crypto exchange authorised in the EU, and the register of all of them

MiCA is the EU's regulation of crypto-assets. Exchanges need an authorisation, and have to publish their trades.
This dataset has the prices of the one large exchange that allows its data to be passed on, Bitstamp, and the
official list of the companies authorised.

- Coverage: one-minute prices from 2011-08-18; single trades from the first run of the collector
- Updates: hourly; the register daily
- Source and licence: [Bitstamp](https://www.bitstamp.net/api/), which "allows the incorporation and
  redistribution of our exchange data"; companies that want it for **commercial purposes** need a licence from
  Bitstamp (partners@bitstamp.net). [ESMA's register](https://www.esma.europa.eu/esmas-activities/digital-finance-and-innovation/markets-crypto-assets-regulation-mica)
  may be reproduced with attribution: "This document has been drafted using material downloaded from ESMA's website"

## Tables

| Table | Description |
|---|---|
| `mica_candles` | open, high, low, close and volume of every minute with trades, every market |
| `mica_trades` | every trade: time, price, amount, side |
| `mica_markets` | the markets: currencies, and whether spot or perpetual |
| `mica_casps` | ESMA's register of authorised companies, one snapshot a day |

```sql
-- Bitcoin in euros, by month
SELECT toStartOfMonth(time) AS month, argMin(open, time) AS open, max(high) AS high, min(low) AS low, argMax(close, time) AS close
FROM datasets.mica_candles WHERE market = 'btceur' GROUP BY month ORDER BY month;
```

## Why only Bitstamp

Of the companies ESMA lists as operating a trading platform, these are the larger ones:

| Exchange | Public trades | Passing them on |
|---|---|---|
| Bitstamp | yes | allowed, commercial use needs a licence |
| Kraken | yes, all since 2013 | forbidden: its terms count "our pricing data" as content not to be made available to third parties |
| OKX Europe | yes | forbidden, "whether for commercial gain or otherwise" |
| Bitvavo | yes | not established: its developer agreement could not be retrieved |

The tables have a `venue` column, so another exchange can be added when it gives permission.

## Good to know

- **Minutes without trades are absent.** The source fills them with the last price and a volume of zero.
- **Perpetuals are not MiCA.** Bitstamp also lists perpetual futures, which fall under MiFID II; `mica_markets.market_type`
  tells them apart. They are included because they come from the same exchange.
- **The register is edited by hand.** `services` is recognised from the wording, since some rows lack the letter.
  A company with several authorisations has several rows.
- The tables are ReplacingMergeTree: use `FINAL` when an exact count matters.
