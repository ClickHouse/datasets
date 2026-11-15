# The One Trillion Row Challenge — a trillion temperature readings from 413 weather stations

A trillion rows of `station;temperature`, and one question asked of them: the minimum, mean and
maximum for each of 413 weather stations. It is Coiled's thousand-fold enlargement of
[the One Billion Row Challenge](../one_billion_row_challenge/) — same schema, same stations, same
distribution — at a scale where the answer stops being about how fast you can parse a line and
starts being about how you move a terabyte.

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

## The published data has 412 stations, not 413

The station list is the One Billion Row Challenge's, and it has 413 names. Coiled's trillion-row
data uses 412 of them: **there is not one row of Zürich in a trillion**. Checked by probing each
name against the primary index — the other 412 are all present, nothing appears in the data that
is not on the list, and the name in `one_trillion_row_challenge_stations` is correctly encoded
(`5AC3BC72696368`), so this is not a mojibake problem at our end.

It matters if you compare the two load paths. The generator here draws from all 413; the import
from Coiled's bucket gives 412. The monitor accepts either.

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

No partitioning either, which is the rule for every table in this collection: on an object-storage
disk each partition is another set of objects to create, merge and delete, and parts never merge
across a partition boundary. `station` leads the sort key, which is the only column a query here
filters or groups on, so it prunes exactly as a partition key would have. A generation run that
goes wrong is undone with `drop_parts_of` rather than in letter-sized pieces.

## No ledger

Same reasoning as the billion-row dataset: nothing is fetched when generating, the rows are
interchangeable draws, and the only thing that can be wrong is how many there are. The monitor
asserts the count, then checks the generator against its own definition — uniform stations, each
station centred on *its own* mean, spread of 10. That last pair catches the only interesting
failure: a generator that quietly lost the per-station offset and produced a plausible-looking
table of noise.
