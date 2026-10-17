-- The load ledger: one row per (endpoint, country, year) asked for, and what came back.
--
-- The unit of work is a year of one country from one endpoint, because that is one request of a
-- few megabytes that the API serves in about three seconds - small enough to redo after an
-- interruption, large enough that 2,500 of them cover everything. A year already in here is never
-- requested again, except the current one, which is refetched until it is over.
--
-- `rows` is counted from query_log rather than from the loader, so the ledger and the table are
-- two independent counts of the same insert and the monitor can reconcile them. The failure this
-- exists to catch is not an error: it is a request that returns 200 with an empty body and a
-- loader that cheerfully records a year as done.
ATTACH TABLE datasets.energy_charts_loaded UUID '2e240436-4540-5e2c-9d81-6f92007ca863'
(
    endpoint LowCardinality(String),
    country LowCardinality(String),             -- or bidding zone
    year UInt16,                                -- 0 for the endpoints that have no year (installed_power)
    rows UInt64,                                -- from query_log
    points UInt64,                              -- what the response contained, before nulls were dropped
    bytes UInt64,                               -- the compressed response
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (endpoint, country, year)
SETTINGS disk = 'energy_charts', refresh_parts_interval = 3600;
