-- Installed generation capacity by technology and region, in MW, one row per year, from SMARD.
-- The denominator for the generation in the table smard. A revision is a newer row: read with FINAL.
ATTACH TABLE datasets.smard_capacity UUID '662f3012-aaf4-5081-8166-67f52b4a011e'
(
    region LowCardinality(String),              -- as in smard
    scope LowCardinality(String),               -- regions overlap: never sum over more than one scope
    series LowCardinality(String),              -- the technologies of smard's actual_generation
    year Date,                                  -- 1 January of the year
    value Float64,                              -- MW
    updated_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(updated_at)
ORDER BY (region, series, year)
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
