-- What every series id in this collection means, taken from the source rather than written here.
--
-- The bulk data comes from the API's v1 endpoints, which identify a series by its human-readable
-- name ("Fossil brown coal / lignite"); v2 returns the same series with a stable id
-- (`fossil_brown_coal_lignite`), a unit and a licence, but serialises thirty times more slowly.
-- So the loader asks v2 once per country for the mapping, stores it here, and uses it to read the
-- cheap v1 responses - and a v1 name that is not in this table FAILS THE LOAD rather than being
-- dropped or guessed at.
--
-- That makes this table the dataset's own dictionary, checkable instead of buried in the loader:
--
--     SELECT country, series, name, unit FROM datasets.energy_charts_series
--     WHERE endpoint = 'public_power' AND country = 'fr' ORDER BY series
ATTACH TABLE datasets.energy_charts_series UUID '3eebfb49-7f1a-5aa3-b69c-3f99ae2b7228'
(
    endpoint LowCardinality(String),            -- public_power, price, cbet, cbpf, installed_power
    country LowCardinality(String),             -- or the bidding zone, for price
    series LowCardinality(String),              -- the v2 id, which is what the data tables carry
    name String,                                -- the v1 name, which is what the v1 responses carry
    description String,
    unit LowCardinality(String),
    -- Verbatim from the response. For price this is the field that decides whether a zone may be
    -- published at all; see energy_charts_price.sql.
    license String,
    timezone LowCardinality(String),            -- the local timezone the source labels its data in
    interval_minutes UInt16,                    -- 15 or 60, and 0 where the source does not say
    checked_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(checked_at)
ORDER BY (endpoint, country, series)
SETTINGS disk = 'energy_charts', refresh_parts_interval = 3600;
