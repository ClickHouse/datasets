-- The collectors themselves: which exist, which project runs them, and what the archive actually
-- holds for each. Discovered by listing the two archives rather than hard-coded, because the
-- RouteViews telnet list and its archive directory names do not entirely agree and collectors are
-- added and retired.
ATTACH TABLE datasets.bgp_collectors UUID '02fb4d7a-9641-5ba3-834e-8614bb0f26f4'
(
    collector LowCardinality(String),
    project LowCardinality(String),             -- routeviews or ris
    base_url String,
    first_month String,                         -- YYYY.MM, as the archive names its directories
    last_month String,
    discovered_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(discovered_at)
ORDER BY collector
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
