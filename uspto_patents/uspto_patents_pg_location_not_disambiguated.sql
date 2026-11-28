-- Locations as written on published applications.
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_location_not_disambiguated UUID 'a8bb0548-5eb6-562d-bce4-9dc87fb88eaf'
(
    rawlocation_id String,
    location_id String,
    raw_city String,
    raw_state LowCardinality(String),
    raw_country LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY rawlocation_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Locations as written on published applications. PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
