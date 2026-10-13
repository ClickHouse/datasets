# GLAM — aggregated Firefox telemetry

Mozilla's own instrumentation of Firefox, aggregated per build: garbage-collection pauses, memory
use, startup time, page load broken down by phase. One row is one metric's full distribution for
one build of one channel, as reported by every Firefox that sent it.

- Source: <https://glam.telemetry.mozilla.org> — the GLAM API, entirely public
- Coverage: whatever GLAM currently serves, roughly the last hundred builds per channel
- Updates: daily
- License: Mozilla publishes GLAM openly; the aggregates carry no per-user data by construction

## Tables

| Table | Description |
|---|---|
| `glam_metrics` | one metric, build and channel: the full histogram plus Mozilla's nine percentiles |
| `glam_requests` | the ledger: every metric asked about, including the ones GLAM has nothing for |

## The browser-side counterpart to `crux` and `rum_archive`

Those two measure how fast *pages* are. This measures how fast *Firefox* is — the engine's own
internals, which no page-level dataset can see. And unlike CrUX it is not Chrome, so the three
together are the only way to compare the two engines' real-world behaviour on their own
populations.

## Distributions, and percentiles that are not derivable from them

Every row carries the whole histogram twice: `histogram` normalised (densities summing to 1) and
`non_norm_histogram` as raw counts, which is the one you can sum across rows.

It also carries nine percentiles. Those are **Mozilla's**, computed over the full client
population before aggregation, and they are not recoverable from the binned histogram — which is
why both are stored. `p50` through `p99_9` are columns rather than a map because "what did the
99th percentile of this metric do across the last hundred builds" is the question the dataset
exists for.

`bucket` is a **String**. A `timing_distribution` buckets by milliseconds and a
`memory_distribution` by bytes, but a boolean or labeled metric buckets by *label* — `'always'`,
`'never'` — so the column holds GLAM's key verbatim. Numeric buckets are stored in numeric order,
so `toFloat64OrNull(bucket)` is safe and the array is a distribution rather than a bag.

## Legacy desktop telemetry is gone, and cannot be recovered here

GLAM still publishes a dictionary of 6,537 pre-Glean probes, and every one of them now answers
*no documents found*: `gc_ms`, `a11y_consumers`, `http_pageload_is_ssl`, `content_paint_time`,
checked across both aggregation levels and all three channels. Firefox migrated to Glean and GLAM
stopped serving the old `firefox` product. What remains is `fog` (Firefox Desktop) and `fenix`
(Firefox for Android).

Their metric universe is not where the documentation points. `performance_pageload_load_time`
works in GLAM but appears in neither the legacy dictionary nor probe-info's `firefox-desktop`
repository — the pageload and GC metrics live in the shared **`gecko`** repository, which both
products draw on. So the universe is firefox-desktop (1,901) + gecko (6,155) = **7,926 metrics per
product**, times three channels.

## Loading

```
lib/run.sh glam populate --local
```

There is no bulk download and no listing endpoint, so the loader enumerates the metric universe
from probe-info and asks GLAM about each metric in turn — about 46,000 questions, most of which
GLAM answers with nothing, because it aggregates only what it can make a distribution of.

`glam_requests` records the empty answers too. That is the point: without it every rerun would ask
GLAM the same tens of thousands of pointless questions, and this is **someone else's public
service with no key and no quota**. For the same reason batches of 100 metrics share a single
INSERT and concurrency is capped at four. Being able to go faster is not a reason to.

The daily update clears the ledger only for metrics that *had* data — those get re-asked because
GLAM recomputes as builds land — while the tens of thousands of empty answers stay recorded.
