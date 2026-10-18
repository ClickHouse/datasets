-- The Chrome UX Report: real-user performance for every origin Chrome has enough traffic to
-- measure, every month since October 2017. One row per origin per month per form factor (and, up
-- to May 2025, per connection type), carrying the full histogram of every metric rather than a
-- summary.
--
-- The histograms are the point. CrUX's own API and most third-party views give you the p75 and
-- the good/needs-improvement/poor split; this is the distribution those are computed from, so you
-- can ask for any percentile, compare whole shapes between months, or watch a bimodal site
-- separate into its fast and slow populations. An LCP histogram is around 600 bins of 100 ms;
-- CLS is 20 bins of 0.05. `start` and `end` are kept rather than inferred because CrUX has
-- changed its binning before and the bins are what the density actually refers to.
--
-- Schema drift is real and is handled by storing the union of every era's columns. CrUX has
-- changed shape repeatedly over eight years: `experimental` appeared in 2019, LCP, CLS and
-- first_input in 2021, INP graduated out of `experimental` in 2023, and in mid-2025
-- `effective_connection_type` and `first_input` were dropped while `round_trip_time` and
-- `navigation_types` arrived. A metric that did not exist in a given month is an empty array
-- here, which is not the same as a metric that existed and had no data.
--
-- No partitioning, and `month` leads the sort key: that is the column you would have partitioned
-- on, and each monthly load then lands in its own key range instead of overlapping every part in
-- the table. The bloom filter on `origin` is what keeps the other big question - one origin's
-- eight-year history - from scanning the whole table.
ATTACH TABLE datasets.crux_origins UUID 'fa2180d1-838b-5d43-b195-073e8ad4641c'
(
    month Date,                                        -- first day of the CrUX month
    origin String,
    form_factor LowCardinality(String),                -- phone, desktop, tablet
    -- '4G', '3G', '2G', 'slow-2G', 'offline'. Empty from 202506, when CrUX dropped it.
    effective_connection_type LowCardinality(String),
    -- experimental.popularity.rank: the top-N bucket this origin falls in (1000, 10000,
    -- 100000, ...), not a position. Null before CrUX started publishing it in 202102.
    rank Nullable(UInt32),
    -- when the browser first painted anything
    first_paint Nested(start Float64, `end` Float64, density Float32),
    -- FCP: first text or image painted
    first_contentful_paint Nested(start Float64, `end` Float64, density Float32),
    -- LCP, a Core Web Vital: largest element painted
    largest_contentful_paint Nested(start Float64, `end` Float64, density Float32),
    -- DOMContentLoaded fired
    dom_content_loaded Nested(start Float64, `end` Float64, density Float32),
    -- the load event fired
    onload Nested(start Float64, `end` Float64, density Float32),
    -- CLS, a Core Web Vital, and the only histogram whose bins are fractions rather than
    -- milliseconds. From experimental.cumulative_layout_shift (201905-202110) and then
    -- layout_instability.cumulative_layout_shift (201911 onwards); they overlap, and the
    -- layout_instability one wins where both exist.
    cumulative_layout_shift Nested(start Float64, `end` Float64, density Float32),
    -- CLS without the session-window cap, which CrUX published alongside the capped one for six
    -- months in 2021 while it was deciding how to define the metric. Empty everywhere else.
    uncapped_cumulative_layout_shift Nested(start Float64, `end` Float64, density Float32),
    -- FID, the Core Web Vital that INP replaced in March 2024. Lived in
    -- experimental.first_input_delay (201806-201910) before first_input.delay (201911-202408),
    -- and is gone from 202409.
    first_input_delay Nested(start Float64, `end` Float64, density Float32),
    -- INP, a Core Web Vital since March 2024. It moved twice: experimental.responsiveness
    -- (202202-202204), experimental.interaction_to_next_paint (202204-202306), then the
    -- top-level column (202304 onwards). All three land here.
    interaction_to_next_paint Nested(start Float64, `end` Float64, density Float32),
    -- connection RTT. Present from 202502
    round_trip_time Nested(start Float64, `end` Float64, density Float32),
    -- TTFB. From experimental.time_to_first_byte throughout
    time_to_first_byte Nested(start Float64, `end` Float64, density Float32),
    -- navigation_types fractions, present from 202502. Zero where the month has none.
    nav_navigate Float32,
    nav_navigate_cache Float32,
    nav_reload Float32,
    nav_restore Float32,
    nav_back_forward Float32,
    nav_back_forward_cache Float32,
    nav_prerender Float32,
    -- experimental.permission.notifications: what users did with the prompt.
    notif_accept Float32,
    notif_deny Float32,
    notif_ignore Float32,
    notif_dismiss Float32,
    retrieved_at DateTime,
    -- One origin across 107 months is the query the month-first sort key cannot serve.
    INDEX origin_bf origin TYPE bloom_filter(0.01) GRANULARITY 4
)
-- PARTITION BY month, which is unusual here - most tables in this repo have no partitioning at
-- all, because on an object-storage disk every partition is another set of objects to create,
-- merge and delete. This one earns it: a month is 25 million rows and 61 GB of staged Parquet,
-- and when an insert dies halfway through (TOO_MANY_PARTS, the memory cap, a killed process) the
-- rows it already committed have to go. drop_parts_of cannot do it - it drops the parts a query
-- id wrote, and a background merge takes them away minutes later - and a mutation is not an
-- option on a plain_rewritable disk. DROP PARTITION is exact, cheap and always works. 107
-- partitions, one per month, is also a reasonable number of them.
ENGINE = ReplacingMergeTree(retrieved_at)
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
PARTITION BY tuple()
ORDER BY (month, origin, form_factor, effective_connection_type)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
