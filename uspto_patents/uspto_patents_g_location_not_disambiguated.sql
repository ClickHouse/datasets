-- Locations as written on the patent, with the disambiguated location they map to.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_location_not_disambiguated UUID 'fe1d2627-68b1-5c30-8b22-cd563f0a7789'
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
COMMENT 'Locations as written on the patent, with the disambiguated location they map to. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
