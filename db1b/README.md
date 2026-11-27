# db1b — what Americans paid to fly, every quarter since 1993

The US Department of Transportation's Airline Origin and Destination Survey (DB1B): a 10% random
sample of every airline ticket for travel on a US carrier, as reported by the airlines each
quarter. Every sampled itinerary, the directional trips it breaks into, and each flight segment,
with the fare paid, the carriers that sold and operated it, and the fare class.

- Source: [BTS TranStats](https://www.transtats.bts.gov/DatabaseInfo.asp?QO_VQ=EFI), Bureau of
  Transportation Statistics
- Licence: public domain (a work of the US government)
- Coverage: 1993 Q1 to the latest quarter BTS has released (2025 Q2 on 2026-11-27); BTS
  publishes each quarter months after it ends
- Updates: weekly check for a new quarter

## Tables

| Table | Rows per quarter | Total (est.) | One row per |
|---|---|---|---|
| `db1b_tickets` | 1.5 M (1993) – 5.2 M (2025) | ~360 M | itinerary: origin, coupons, round trip, fare |
| `db1b_markets` | 2.8 M – 8.5 M | ~690 M | directional trip (origin to destination, connections included), with its prorated fare |
| `db1b_coupons` | 4.8 M – 12.3 M | ~970 M | flight segment: airports, ticketing and operating carrier, fare class |
| `db1b_quarters` | | ~400 | table-quarter loaded: the load ledger |

Rows per quarter are measured on the files of 1993 Q1, 2000 Q1, 2012 Q3 and 2025 Q2; the totals are
estimated from the size of every published file and are replaced by the loaded counts in
[`queries/01_what_is_loaded.sql`](queries/01_what_is_loaded.sql).

The three tables join on `itin_id` (tickets to markets and coupons) and `mkt_id` (markets to
coupons). Every table carries `year` and `quarter` first in its sort key, then the airports, so a
route over time and a quarter across all routes are both cheap.

## Reading the fares correctly

**Filter before you average.** The raw fare column includes things that are not ticket prices:

- `itin_fare = 0` — usually award tickets, but how a carrier reports one is up to it. They were
  6% of 1993 itineraries and under 0.1% of 2025's, a collapse far steeper than any fall in
  frequent-flyer travel.
- `dollar_cred = false` — fares the reporting carrier itself flags as not credible.
- `bulk_fare = true` — package and consolidator fares, whose price is not a ticket price.

BTS's own average-fare release keeps credible, non-bulk fares of at least $25:

```sql
SELECT year, round(sum(itin_fare * passengers) / sum(passengers), 2) AS avg_fare
FROM datasets.db1b_tickets
WHERE dollar_cred AND NOT bulk_fare AND itin_fare >= 25
GROUP BY year ORDER BY year
```

| | 1993 Q1 | 2000 Q1 | 2012 Q3 | 2025 Q2 |
|---|---|---|---|---|
| average fare | $316.90 | $338.58 | $361.91 | $374.36 |
| sampled itineraries | 1.49 M | 2.39 M | 3.34 M | 5.17 M |

Fares are **nominal dollars, taxes and fees excluded**, per passenger. A row with `passengers = 3`
is three people on the same itinerary at the same fare: weight by `passengers`, and multiply by
ten for an estimate of real traffic.

`mkt_fare` on db1b_markets is BTS's proration of the ticket fare to each direction by distance,
not something the traveller paid separately.

## Codes worth knowing

- `itin_geo_type` / `mkt_geo_type` / `coupon_geo_type`: 0 international, 1 non-contiguous
  domestic (Alaska, Hawaii, territories), 2 contiguous domestic (lower 48).
- `coupon_type`: A is a US reporting carrier between US points; D is a non-reporting carrier or a
  surface segment; B, C, E-G are the international and foreign-carrier cases.
- `fare_class`: X/Y restricted/unrestricted coach, D/C business, G/F first, U unknown. Each
  carrier defines its own classes and BTS does not recommend the column for analysis.
- `trip_break = 'X'` marks the segment after which the traveller stops over — the far end of a
  round trip.
- Carrier columns hold two-character codes; `--` in tk_carrier or op_carrier on a market means it
  changes within the market (see the `*_group` columns).
- `origin_city_market_id` groups airports that serve one metro area: 30721 is Boston with
  Providence and Manchester, 32457 the Bay Area with SFO, OAK and SJC.

## Loading

BTS serves the survey two ways, and both are used:

- **PREZIP files**, one zip per table and quarter, for Ticket and Market from 2000 Q1 and Coupon
  from 2001 Q1 — 302 files and 28.4 GB as of 2026-11-27, no holes.
- **The TranStats field-selection form** for everything earlier: 1993–1999 and the coupons of
  2000. BTS builds these files on request and resets the connection after about five minutes,
  which a whole quarter of coupons exceeds, so each quarter is requested once per state and
  territory (54 small exports, seconds each) by [`form.py`](form.py) and reassembled. The
  geography filter selects a coupon when either end is in the state, so the pieces overlap and
  are de-duplicated on load; the identity *coupons = tickets' coupons = markets' coupons* is
  checked for the quarter before it is recorded, which is what proves the pieces add up to the
  whole. The form's CSV has the same columns in the same order under different names, no quotes
  and CRLF line ends.

The loader takes the PREZIP quarters first and the form quarters after them, one table-quarter at
a time. Each is checked before it is recorded in `db1b_quarters`: the header must be exactly the
expected one, and the rows inserted and the rows the table holds for that quarter must both equal
the data lines in the file. A quarter left half-loaded by an interrupted run is removed before it
is loaded again. The first failure stops the run rather than skipping ahead, so a refusing server
cannot leave a silently partial table; the monitor checks that every quarter from the first to the
newest is present and that the ledger agrees with the tables.

A quarter BTS re-issues after it has been loaded is not picked up automatically. To reload one,
delete its rows from the three tables and its rows from `db1b_quarters`, then run `update`.

Smoke test: `DB1B_FROM=2025 DB1B_KINDS=Ticket lib/run.sh db1b populate`.

## See also

- [`ontime`](../ontime/) — every US domestic flight's schedule and delay, from the same BTS
  library; join on carrier, airport and quarter.
