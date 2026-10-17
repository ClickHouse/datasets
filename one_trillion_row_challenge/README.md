# The One Trillion Row Challenge

Coiled took [the billion-row challenge](../one_billion_row_challenge/) and multiplied it by a
thousand. Same schema, same 413 stations, same distribution, same question — min, mean and max per
station — at a scale where the answer stops being about how fast you can parse a line and starts
being about how you move a terabyte.

- Source: [coiled/1trc](https://github.com/coiled/1trc) — `s3://coiled-datasets-rp/1trc`,
  **requester-pays**; see *Imported or generated* below
- Rows: **1,000,000,000,000**
- Updates: none. A fixed specification, not a feed
- License: the challenge and its generator are open; the station list is adapted by 1BRC from
  [simplemaps world cities](https://simplemaps.com/data/world-cities), CC BY 4.0

## Tables

| Table | Rows | Description |
|---|---|---|
| `one_trillion_row_challenge` | 1,000,000,000,000 | one measurement: a station and a temperature |
| `one_trillion_row_challenge_stations` | 413 | the stations and the mean each one is drawn around |

## Imported or generated

The loader does both, and which one you get depends on whether there are AWS credentials in
`config.env`.

**Imported.** Coiled published their copy: 100,000 Parquet files of ten million rows each, named
`measurements-{n}.parquet`, columns `station` and `measure`. The bucket is requester-pays — that is
what the `-rp` in `coiled-datasets-rp` means — so reading it needs credentials and bills the egress
on a few terabytes to whoever reads. With `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` set, the
loader installs them as an endpoint-scoped server config along with the
`x-amz-request-payer: requester` header, so that neither the key nor the header ever appears in a
query. That is the same arrangement [`arxiv`](../arxiv/) uses, and for the same reason: a secret
passed as an `s3()` argument lands in `system.query_log`.

**Generated.** Without credentials there is still a dataset to be had, because 1TRC is not a
measurement of anything — it is a trillion draws from a distribution that is published in full.
From Coiled's `generate_data.py`: pick a station uniformly from the lookup table, draw N(0, 10),
add that station's mean, round to one decimal. That is character for character the 1BRC generator.

**The honest difference.** An imported copy is comparable with everyone else's published timings
row for row; a generated one is comparable only in distribution. For a benchmark whose answer is
min/mean/max per station over a trillion normal draws, those agree to several decimal places. For
anything that depends on the exact bytes, they do not. Two people running
`CreateMeasurements.java` are in exactly the same position.

## What it costs, either way

Measured on this machine with six other backfills running:

| | |
|---|---|
| generation rate | ~1.8 million rows/s → a trillion rows is **about six days** |
| table size | 1.23 bytes/row → **about 1.2 TB** |
| import instead | ~2.5 TB over the wire, billed as AWS egress to your credentials |

Neither is something to start without meaning to. `ONETRC_ROWS` exists so that a tenth or a
hundredth of the challenge can be had in hours:

```
ONETRC_ROWS=10000000000 one_trillion_row_challenge/populate/run.sh    # 1%, about two hours
one_trillion_row_challenge/populate/run.sh                            # the whole thing
ONETRC_FORCE_GENERATE=1 one_trillion_row_challenge/populate/run.sh    # generate despite credentials
```

Safe to interrupt and safe to re-run: the generator tops up to the target rather than starting
over, so an interrupted run costs the chunk it was in the middle of and nothing else. At six days
that is the property that matters most. The log prints a rate and an estimated time remaining after
every chunk, because at this scale "it is still going" is not useful and you need to know whether
to come back in an hour or on Thursday.

## Schema

Identical to the billion-row table, chosen the same way and for the same measured reasons —
`Decimal32(1)` with `CODEC(T64, ZSTD(1))`, which is both the natural type and, in a seven-way
comparison, the smallest. The full table of measurements is in
[`one_billion_row_challenge/README.md`](../one_billion_row_challenge/README.md#not-stored-as-the-original-text).

One difference: this table is **partitioned by the station's first letter**, 27 partitions, where
the billion-row one has no partitioning at all. Nothing about the data wants partitioning — a row
is a station and a number. But a trillion rows in a single partition is one merge tree that every
background merge has to walk, and the load runs for days. Twenty-seven independent ones make the
merges independent and let a generation run that goes wrong be undone in pieces. It costs a
partition key no query will ever filter on, which is the cheapest thing here.

## No ledger

Same reasoning as the billion-row dataset: nothing is fetched when generating, the rows are
interchangeable draws, and the only thing that can be wrong is how many there are. The monitor
asserts the count, then checks the generator against its own definition — uniform stations, each
station centred on *its own* mean, spread of 10. That last pair catches the only interesting
failure: a generator that quietly lost the per-station offset and produced a plausible-looking
table of noise.
