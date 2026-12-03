# AMPLab Big Data Benchmark, resurrected

The [AMPLab Big Data Benchmark](https://web.archive.org/web/20261011060644/https://amplab.cs.berkeley.edu/benchmark/)
(UC Berkeley, 2014): synthetic web analytics modelled on Pavlo et al. (SIGMOD 2009), at three
scales — `tiny`, `1node`, `5nodes` — with three query types: scan, aggregation and join. It is
one of the most cited benchmarks in the field and **its data no longer exists in public**.

This is a reconstruction. It is not Berkeley's bytes and cannot be; what it is, and how close
it gets, is set out below in detail, because a benchmark whose data has quietly changed is
worse than one with no data at all.

- Source: **generated here**, by [`gen.c`](gen.c), from two surviving specifications — the
  scale table on the benchmark's own page, and [Intel HiBench](https://github.com/Intel-bigdata/HiBench),
  the generator Berkeley used
- Coverage: `rankings` and `uservisits` at all three scales — 109,001,200 and 940,010,000 rows
- Updates: none. A generator with no seed to change
- License: nobody's. These are pseudorandom numbers

## The source bucket is closed, and there is no copy of it anywhere

`s3://big-data-benchmark` returns **403 to everything** — signed, unsigned, and with
`--request-payer requester` — on `ListObjectsV2`, on `HeadObject`, and on every object key the
loader knows, over both the virtual-hosted and path-style endpoints. Checked 2026-11-13 from
an account with valid credentials in the bucket's own region. The bucket still exists (S3
answers with `x-amz-bucket-region: us-east-1`) but its policy no longer admits anybody outside
its owner. **AWS credentials do not fix it**; that was the obvious theory and it is wrong.

The project around it is gone too. `https://amplab.cs.berkeley.edu/benchmark/` no longer
answers at all - its certificate stopped validating and the host now refuses the connection -
so every link here goes to the Wayback Machine instead:
[the benchmark page](https://web.archive.org/web/20261011060644/https://amplab.cs.berkeley.edu/benchmark/)
and [the AMPLab site it sat on](https://web.archive.org/web/2024/https://amplab.cs.berkeley.edu/).
[`amplab/benchmark`](https://github.com/amplab/benchmark) on GitHub is still up and still has
`runner/prepare_benchmark.py`, and every path in it is an `s3n://big-data-benchmark/pavlo/...`
URL into the dead bucket.

Searched for a mirror and did not find one:

| Where | Result |
|---|---|
| `clickhouse-public-datasets`, `clickhouse-datasets` | no `amplab` prefix |
| Hugging Face datasets | no match for `amplab` |
| archive.org | no item containing both the benchmark and its table names |
| ClickHouse's own [example-datasets page](https://clickhouse.com/docs/getting-started/example-datasets/amplab-benchmark) | still documents the dead bucket |
| Forks of `amplab/benchmark` | the same `s3n://` paths |


## What the reconstruction is held to

Two things about the original survived its deletion, and together they are a usable
specification.

**The scale table**, from the benchmark page (Wayback, 11 October 2026):

| suffix | scale | rankings rows | rankings bytes | uservisits rows | uservisits bytes |
|---|---|---|---|---|---|
| `/tiny/` | small | 1,200 | 77.6 KB | 10,000 | 1.7 MB |
| `/1node/` | 1 | 18,000,000 | 1.28 GB | 155,000,000 | 25.4 GB |
| `/5nodes/` | 5 | 90,000,000 | 6.38 GB | 775,000,000 | 126.8 GB |

The row counts here are **exact**: the generator distributes its rounding error so the totals
land on those numbers rather than near them, and the monitor asserts all six. The byte counts
come out at 95–97% of the published ones — 73.9 KB against 77.6 KB for tiny rankings — which
is a URL three characters shorter on average than Berkeley's. HiBench draws URL length
uniformly from 10 to 100 and so does this, so whatever the extra three bytes were, they were
not in the generator.

**The generator's semantics**, from `autogen/src/main/java/HiBench/{HiveData,HtmlCore,Visit}.java`:

| column | how it is made |
|---|---|
| `pageURL` | 10 to 100 random lowercase letters, length uniform |
| `pageRank` | **the page's inbound link count** |
| `avgDuration` | 1 to 99 |
| `sourceIP` | `a.b.c.d`, a and d in 1–254, b and c in 0–254 |
| `visitDate` | uniform between the epoch and **2012-05-01**, hard-coded in `Visit.java` |
| `adRevenue` | a float in [0, 1) |
| `UserAgent` | one of 34 strings at their published weights, plus a 24.4% tail of synthesised ones |
| `cCode`, `lCode` | ISO3 country and `COUNTRY-LANG`, from Java's locale table |
| `searchWord` | one of 1,000 words sampled from HiBench's own 99,171-word list |
| `duration` | 1 to 10 |

`pageRank` is the one that matters. It is not a random number: it is how many times the page
is linked to, which is also how many `uservisits` rows that URL has. Queries 2 and 3 join the
two tables and group by rank, and a generator that drew the two independently would turn the
benchmark into noise. Here both tables are computed from the same function of the page id, so
they agree by construction — and the monitor checks every page at every scale.

## What is invented, and what is missing

**The in-degree distribution.** HiBench gets it by generating a corpus of HTML documents and
counting the links in them. Those documents were, in Berkeley's words, "sampled from the
Common Crawl document corpus", which is not reproducible. So the distribution is modelled
instead: a Zipf law with exponent 0.9 over a pseudorandom ordering of the pages, scaled to the
published totals. The mean comes out at 8.33 links a page for tiny and 8.61 for the larger
scales, which is what the published row counts imply, and the tail is long — the most-linked
page of the tiny scale has 623 inbound links against a mean of 8.

**The `documents` table is not here.** The third table of the benchmark is 6.8 MB, 29 GB and
136.9 GB of HTML at the three scales, and it is the one part that was real rather than
synthetic. Generating 166 GB of invented HTML and calling it Common Crawl would be a
fabrication; query 4, the UDF query that reads it, therefore cannot be run against this
dataset. Queries 1, 2 and 3 can.

**Language codes longer than two letters.** The published schema has `lCode FixedString(6)`,
which fits `USA-EN` and not `MAR-SHI`. Java's modern locale table has 228 three-letter
language codes that its 2014 version did not, and including them would mean changing a schema
that came from the original data. They are dropped: 628 of the 856 locale rows are kept.

**Your numbers are not comparable with published AMPLab results.** Different bytes, different
link graph. Treat it as a benchmark of the same *shape* — same schema, same queries, same
scales, same distributions — and not as the same data.

## Reproducing it

```
gcc -O2 -o gen gen.c -lm
./gen rankings   18000000 155000000 dict
./gen uservisits 18000000 155000000 dict
```

About four seconds for ten million uservisits rows, 290 MB/s, single-threaded. There is no
seed argument because there is nothing to seed: every value is a pure function of the page id,
so any row can be regenerated on its own and two runs are byte-identical.

`dict/` holds the three dictionaries, derived once from HiBench and checked in rather than
fetched, because the repository they come from is archived and the derivation needs a JVM:
`user_agents.txt` is the weighted expansion of `RawData.rawUAgents`, `country_codes.txt` is
`Locale.getAvailableLocales()` filtered to two-letter languages, and `search_keys.txt` is a
thousand words drawn from HiBench's `words` resource.


## Tables

| Table | Rows | Description |
|---|---|---|
| `amplab_rankings_{tiny,1node,5nodes}` | 1.2 k / 18 M / 90 M | Page URL, page rank, average duration |
| `amplab_uservisits_{tiny,1node,5nodes}` | 10 k / 155 M / 775 M | Visits: source IP, URL, date, revenue, user agent, ... |

## Example queries

The three benchmark queries are in [`queries/`](queries/) — scan, aggregation and join, as
Pavlo et al. defined them. The fourth, the UDF query over the `documents` table, is not here
because that table is not; see above.
