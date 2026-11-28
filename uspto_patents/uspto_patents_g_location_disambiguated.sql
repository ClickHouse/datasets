-- Disambiguated locations of inventors and assignees, geocoded.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_location_disambiguated UUID 'fdccf3ce-fa79-55c5-b7a6-ae046ed44769'
(
    location_id String,
    disambig_city String,
    disambig_state LowCardinality(String),
    disambig_country LowCardinality(String),
    latitude Nullable(Float64),
    longitude Nullable(Float64),
    county String,
    state_fips LowCardinality(String),
    county_fips LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY location_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Disambiguated locations of inventors and assignees, geocoded. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
