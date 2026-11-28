-- Disambiguated locations (the pre-grant releases copy).
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_location_disambiguated UUID 'c43e701c-f5f9-532e-ac74-5e076c62c0dd'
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
COMMENT 'Disambiguated locations (the pre-grant releases copy). PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
