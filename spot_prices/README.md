# Spot instance prices — what a discarded server-hour cost on AWS, Azure and GCP since 2014

What a discarded server-hour cost, minute by minute, across AWS, Azure and GCP — from April 2014
to the present. Spot (or "preemptible", or "low-priority") capacity is sold off a datacentre's
spare inventory at a price that moves with demand and can be reclaimed at a few minutes' notice,
so this is one of the few published, continuous price signals for raw compute.

- Sources: the AWS `DescribeSpotPriceHistory` API, and [SpotLake](https://github.com/kmu-bigdata/spotlake)
  (Kookmin University, CC-BY-4.0) for the 2023–2024 cross-cloud archive. See
  [`LICENSE-spot-prices.txt`](LICENSE-spot-prices.txt).
- Updates: every 5 minutes for the AWS event feed, plus an hourly fill of its gaps from a second
  collector's copy (see Coverage); the archive half is a one-off import.

## Tables

| Table | Rows | Description |
|---|---|---|
| `spot_prices` | 2.8 bn | One price observation: cloud, region, zone, instance type, product, price, time |
| `spot_placement_scores` | ~1 bn | Can you actually *get* the capacity — AWS and Azure placement scores, by how many you ask for |
| `spot_prices_sources` | ~70 | The import ledger — one row per archive unit, with its measured span and file count |

`spot_placement_scores` answers the other half of the question. A price tells you what an
interruptible machine costs; a placement score (1–3) tells you how likely you are to get one at
all, and it is published *per requested count* — the same instance type scores 3 for one machine
and 1 for fifty. It comes from SpotLake's FGCS reproducibility artifact and is **sample months,
not a series**: June 2025 and March 2026, plus six days of a January 2024 AWS probe. Score `-1`
is the vendor declining to answer, not a low score — exclude it from averages.

## Two kinds of row, and why it matters

`observation` distinguishes them, and conflating them is the mistake this dataset invites:

- **`event`** — AWS told us the price *changed* to this, at this instant. Irregular by nature.
- **`snapshot`** — somebody asked what the price *was*, on a fixed cadence: every ten minutes for
  AWS, hourly for Azure and GCP.

So `count()` means "how often the price moved" for events and "how long the collector ran" for
snapshots, and `avg(price)` over events averages *changes*, not time. For a time-weighted answer,
use the snapshots.

Likewise `zone` is an availability zone **name** (`us-east-1a`) in the API half and an
availability zone **id** (`use1-az1`) in the SpotLake half. A name is a per-account alias for an
id, so the two do not join. Region, instance type and time do.

## Coverage

| Cloud | From | To | Cadence | Gaps |
|---|---|---|---|---|
| AWS (events) | 2014-02-16 | now | price changes | 2015-08-24 → 2016-12-04; 2026-01-07 → 2026-08-16 |
| AWS (snapshots) | 2023-01 | 2024-05 | 10 min | 2023-09 ends on the 18th; 2023-10 is missing 629 slots |
| Azure | 2023-01 | 2024-05 | hourly | `IF` absent before 2023-02; **4.7M rows with no region, 2023-06-16 08:00→06-24 15:00** |
| GCP | 2023-01 | 2024-05 | hourly | no zone, no interruption frequency |

`spot_prices_sources` is the authoritative coverage map: one row per archive unit, with the time
span and file count actually measured rather than assumed from the filename.

### The November 2017 cliff

Counting AWS events across late 2017 measures the pricing *mechanism*, not the market. Spot was
a real auction until then, so the clearing price moved constantly — **36.9 million** changes in
November 2017. AWS replaced bidding with prices that "adjust gradually", and December 2017 has
3.0 million, January 2018 has 738 thousand. 2017 alone holds 410 million of this table's AWS
events; the five years after it hold fewer between them.

Only the AWS event feed is live; it needs credentials with `ec2:DescribeSpotPriceHistory` and the
API returns at most 90 days, so a cold start cannot recover the gaps above.

The AWS events from 2024-06-08 to 2026-01-07 come from a second collector running the same API
loop into a ClickHouse Cloud service — the one the 2024 JSON archive came from. Over the months
both cover, the two agree row for row. The hourly update copies from it **only the windows where
our own collector was silent** for more than fifteen minutes, so if that collector moves forward
it fills our outages automatically. It never copies a window our collector already covers,
because zone names are account-local aliases and the same price change seen from two accounts
would not deduplicate. Those rows are `source = 'aws-api'` like the rest; their ledger units are
`aws-api/cloud/<from>`.

The SpotLake half stops at 2024-05 because that is where the copy we were granted ends. The
service's own demo at <https://spotlake.ddps.cloud/> caps a query at 20,000 points over one
month, and the lab hands out the bulk archive by request
([form](https://forms.gle/zUAqmJ4B9fuaUhE89)) rather than publishing it — so bringing the
cross-cloud window forward means asking them, not crawling them.

## Example queries

See [`queries/`](queries/).
