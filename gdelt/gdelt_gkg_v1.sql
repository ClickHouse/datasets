-- The GDELT 1.0 Global Knowledge Graph: daily article-level records from April 2013 to the
-- present, kept alongside the 2.0 graph rather than merged into it.
--
-- Not a subset of gdelt_gkg. The 1.0 graph is eleven coarse columns against 2.0's twenty-seven,
-- with no character offsets, no GCAM, no quotations and no images, and its THEMES and TONE are
-- encoded differently. Mapping it onto the 2.0 schema would mean inventing twenty empty columns
-- and silently changing the meaning of the three that do line up, so it keeps its own table.
--
-- It is worth having for the two years before 2.0 existed, and because its daily granularity
-- makes long-range theme series cheap to compute.
ATTACH TABLE datasets.gdelt_gkg_v1 UUID 'bb947fec-f126-5e08-a020-b235ca01addd'
(
    date Date,
    num_articles UInt32,
    counts String,
    themes String,
    locations String,
    persons String,
    organizations String,
    tone String,
    cameo_event_ids String,                   -- the gdelt_events rows this record refers to
    sources String,
    source_urls String,
    retrieved_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(retrieved_at)
ORDER BY (date, source_urls)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
