# MiFID — every trade on the European exchanges that let their data be passed on

Trades in shares, ETFs, bonds, certificates and derivatives on Xetra, Börse Frankfurt, Tradegate, Eurex, EEX,
Nasdaq Nordic and Baltic, Cboe Europe and gettex, from the delayed files that EU law obliges them to publish.

> **Not for commercial use without a licence from the venue.** Source: Deutsche Börse, Nasdaq, Cboe Europe,
> gettex. **Data delayed at least 15 minutes.** Keep both statements with the data. See [Terms](#terms).

- Coverage: from the first run of the collector. **There is no earlier history:** the venues delete the files
  after one or two days, and nobody publishes an archive
- Updates: hourly; Deutsche Börse and most of Nasdaq once a day, after the day is over

Article 13 of MiFIR, the regulation that came with MiFID II, obliges every trading venue to publish its trades
free of charge 15 minutes after the fact. Every venue does so in a format and a place of its own.

## Table

`mifid_trades`: one row per published trade, about 30 million a trading day.

**Nine rows in ten are not trades in shares, or trades at all in the usual sense:** they are certificates and warrants on
Frankfurt (`DXSC`) and gettex (`GETTEX_MUND`), and 98% of those are published with a **quantity of 0**. For trades
that moved something, add `quantity > 0`. `feed` selects what you want:

| `feed` | Venue | Published |
|---|---|---|
| `DETR` | Xetra | daily file |
| `DFRA`, `DXSC` | Börse Frankfurt; its certificates and warrants | daily file |
| `DGAT` | Tradegate | daily file |
| `DEUR`, `DEEX`, `DPOW` | Eurex; EEX power and gas derivatives | daily file |
| `NASDAQ_EQUITY`, `NASDAQ_ETP`, `NASDAQ_FIXED_INCOME` | Stockholm, Helsinki, Copenhagen, Iceland | daily file |
| `NASDAQ_DERIVATIVES`, `NASDAQ_SPOTLIGHT` | the same: derivatives, the growth market | every minute |
| `NASDAQ_BALTIC_EQUITY`, `NASDAQ_BALTIC_FIXED_INCOME` | Tallinn, Riga, Vilnius | daily file |
| `NASDAQ_APA`, `CBOE_CAPA` | trades between banks, reported through Nasdaq and Cboe NL | every minute |
| `CBOE_CEUX` | Cboe Europe, Amsterdam | every minute |
| `CBOE_BATE`, `CBOE_CHIX`, `CBOE_BOTC` | Cboe Europe, London: the UK's copy of the same rules | every minute |
| `GETTEX_MUNC`, `GETTEX_MUND` | gettex, Munich | every 15 minutes |

```sql
-- SAP on every venue
SELECT date, venue, count() AS trades, sum(quantity) AS shares, min(price), max(price)
FROM datasets.mifid_trades
WHERE isin = 'DE0007164600' AND price_currency = 'EUR' AND NOT has(flags, 'CANC')
GROUP BY date, venue ORDER BY date, shares DESC;
```

There are no company names in the source, only ISINs. `gleif_lei_mappings` maps an ISIN to its issuer.

## Before you add things up

- **Cancellations are rows.** A trade that was cancelled is there, and so is its cancellation, with `CANC` in
  `flags`. The same goes for amendments (`AMND`).
- **`quantity` can be NULL**, for instruments traded by nominal value: use `notional_amount`.
- **`date` is the day of the file.** A large trade may be published days after it was made; `time` has the truth.
- **A share that trades in two currencies** has prices in both. `GBX` is pence.
- **One trade can be reported twice**, on an order book and by an APA, or by both sides of it. This is not a
  consolidated tape.

## What is missing

- **Euronext, LS Exchange (Lang & Schwarz)**: their terms forbid passing the data on.
- **Pre-trade data** (quotes and order books), which the venues publish as well.
- **Fields of the bond and derivative files** that Nasdaq adds: whether a trade is to be cleared, the number of
  transactions, and the third-country venue.
- Venues not examined yet: Stuttgart, Vienna, Warsaw, Madrid, Athens, and the bond platforms.

## Terms

- **Deutsche Börse**: free of charge as long as the data is not commercialised, which includes passing it on
  for a fee and selling services made with it
  ([Market Data Policy Guidelines](https://www.mds.deutsche-boerse.com/mds-en/real-time-data/agreements), part II, 7;
  [files](https://mds.deutsche-boerse.com/mds-en/real-time-data/Delayed-data))
- **Nasdaq**: "Non-commercial use of the data is free. All other uses of the data including use within commercial
  products or services may be subject to fees" ([files](https://tradereports.nasdaq.com))
- **Cboe Europe**: Cboe must be named as the source, with a notice of the delay, wherever the data is shown
  ([files and disclaimer](https://www.cboe.com/markets/eu/equities/transparency-data))
- **gettex**: published free of charge under the regulation; the page states no conditions
  ([files](https://www.gettex.de/en/trading/delayed-data/posttrade-data/))

## Loading

`update/run.sh` downloads what the table does not have and inserts it. The table is its own ledger:
`(feed, file_time)` names the source file of each row. A batch that was interrupted is deleted and inserted again
by the next run. A source that fails does not hold up the others.

- Deutsche Börse and Nasdaq also have a file per minute. Where the daily file holds the same trades it is the only
  one downloaded. That was checked by comparing minutes of 2026-12-21: all rows of Xetra, Frankfurt, Tradegate, Eurex,
  EEX and the Nasdaq shares, ETFs, bonds and Baltic shares are in the daily files. Not checked: Frankfurt certificates
  (`DXSC`). Nasdaq's daily file of derivatives lacks about a quarter of the trades, so those are loaded by the minute.
- Deutsche Börse answers with an HTML page instead of a file after some hundreds of requests. The collector takes
  only what unpacks as gzip, and asks again an hour later.
- Cboe's files can only be found on the same day, because a part of their address changes. If the collector is down
  for a whole day, that day of Cboe is lost.
- Nasdaq drops requests whose user agent it does not know, without an answer, and refuses more than about eight
  requests a minute. It is asked every 15 seconds, which takes 50 minutes of the hour. gettex refuses parallel downloads.
