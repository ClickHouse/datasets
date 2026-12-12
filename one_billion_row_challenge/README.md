# The One Billion Row Challenge — a billion temperatures from 413 weather stations

A billion temperature measurements from 413 weather stations, and the question that made them
famous: what is the min, mean and max for each station?

- Source: [gunnarmorling/1brc](https://github.com/gunnarmorling/1brc) — generated, not downloaded;
  see *There is no file* below
- Rows: exactly **1,000,000,000**
- Updates: none. The challenge is a fixed specification, not a feed
- License: the challenge is Apache-2.0. The station list is adapted by 1BRC from
  [simplemaps world cities](https://simplemaps.com/data/world-cities), CC BY 4.0

## Tables

| Table | Rows | Description |
|---|---|---|
| `one_billion_row_challenge` | 1,000,000,000 | one measurement: a station and a temperature |
| `one_billion_row_challenge_stations` | 413 | the stations and the mean each one is drawn around |

```sql
-- The challenge itself.
SELECT station, min(temperature), round(avg(temperature), 1) AS mean, max(temperature)
FROM datasets.one_billion_row_challenge
GROUP BY station ORDER BY station;
```

The table is **1.14 GiB** — 1.229 bytes per row, exactly the figure the 50-million-row codec
measurement predicted. The query above takes **37 seconds** here, reading all of it out of object
storage on a machine running six other backfills; published single-node figures on local NVMe are
around a second. Both numbers are about where the bytes live, not about the engine.

## There is no file

1BRC ships a *generator*, not a dataset. Everyone who takes part runs `CreateMeasurements.java` and
gets their own billion rows; there is no canonical `measurements.txt` to download, and there never
was. So this dataset is generated too — by ClickHouse, server-side, from the same 413 stations and
the same distribution.

The original is three lines:

```java
double measurement() {
    double m = ThreadLocalRandom.current().nextGaussian(meanTemperature, 10);
    return Math.round(m * 10.0) / 10.0;
}
WeatherStation station = stations.get(ThreadLocalRandom.current().nextInt(stations.size()));
```

Uniform station, Gaussian around that station's own mean with σ = 10, rounded to one decimal. All
three are reproduced exactly, including the third:

- `randNormal` will not take a per-row mean — *"Parameter number 0 of function randNormal must be
  constant"* — and N(μ, σ) = μ + N(0, σ), so the station's mean is added to a standard draw. Its
  second argument is the **standard deviation** despite the documentation calling it a variance:
  measured, `randNormal(18, 10)` has σ = 9.993.
- Java's `Math.round` is round-half-**up**; ClickHouse's `round()` is round-half-**even**, so
  `round(2.5)` is 2 where Java gives 3. `floor(x * 10 + 0.5)` is half-up for every value including
  negatives — `Math.round(-2.5)` is −2 and `floor(-2.5 + 0.5)` is −2 — so that is what is used. It
  affects a vanishing fraction of draws and would never be noticed; the faithful line costs nothing.

The 413 stations are checked in as [`stations.tsv`](stations.tsv) rather than fetched at load time.
The list *is* the definition of the dataset: fetching it at load time would make the data depend on GitHub being
up, and a silent change upstream would silently change what this table means.

## Not stored as the original text

The generated file is 13 GB of `Hamburg;12.0` lines whose only interesting property is that it is
slow to parse. Preserving that would preserve the parsing problem rather than the data, so what is
kept is the measurement.

`temperature` is `Decimal32(1)` with `CODEC(T64, ZSTD(1))`, which is both the natural type — the
challenge is defined on one fractional digit and asks for its answer rounded to one — and, measured
over 50 million rows on this machine, the smallest:

| type | codec | size | bytes/row |
|---|---|---|---|
| `Decimal32(1)` | `T64, ZSTD(1)` | **58.61 MiB** | **1.229** |
| `Int16` | `T64, ZSTD(1)` | 58.46 MiB | 1.226 |
| `Int16` | `ZSTD(1)` | 66.14 MiB | 1.387 |
| `Decimal32(1)` | default | 73.66 MiB | 1.545 |
| `Decimal32(1)` | `ZSTD(1)` | 74.28 MiB | 1.558 |
| `Float32` | default | 88.47 MiB | 1.855 |
| `Int16` | default | 94.62 MiB | 1.984 |

Two things in that table. **T64 is worth 20% on its own**, because the values are tenths of a degree
in a band a few thousand wide and T64 transposes away the bits that never change. And once it has,
the four-byte `Decimal32` and the two-byte `Int16` land within 0.25% of each other — the width stops
mattering once the codec is reading the actual entropy rather than the representation. So there is
no reason to store tenths in an `Int16` and make every query divide by ten.

`ORDER BY station`, which collapses the `LowCardinality` column to almost nothing and makes a
single-station query a seek. There is no second dimension to trade away: a row is a station and a
number.

## No ledger

Every other loader in this collection keeps a ledger and reconciles it against the files it
fetched, because the failure that matters there is an insert that exits zero having written nothing
from a file that had something. Nothing is fetched here. The rows are interchangeable draws from a
published distribution, and the only thing that can be wrong is how many there are — which
`count()` answers exactly.

So the generator tops up to the target instead: a run that dies halfway leaves a short table, and
the next run adds the difference. The monitor asserts the count is exactly a billion, and then
checks the generator against its own definition — that stations are uniform, that each station's
measurements centre on *its own* mean, and that the spread is 10. That last pair is the one that
would catch the only interesting failure, a generator that quietly lost the per-station offset and
produced a perfectly plausible-looking table of noise.

## Loading

```
one_billion_row_challenge/populate/run.sh       # about nine minutes on a busy machine
ONEBRC_ROWS=10000000 one_billion_row_challenge/populate/run.sh   # a small one, for testing
```
