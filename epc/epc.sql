-- Energy Performance Certificates for England and Wales: every certificate, placed on a map.
--
-- A building sold or let in England or Wales needs an EPC, and the assessor grades it A to G
-- on its modelled energy use. This is the certificate register joined to coordinates, so the
-- grades can be mapped and joined to any other British geography.
--
--     SELECT current_rating, count() FROM datasets.epc GROUP BY current_rating ORDER BY 1
--
-- ONE ROW IS ONE CERTIFICATE, NOT ONE BUILDING, and this is the thing to know before using it.
-- A property is re-assessed when it is sold again or improved, and each assessment lodges a new
-- certificate; 26% of UPRNs here carry more than one row, and for more than half of those the
-- rating differs between rows because the building genuinely changed.
--
-- THERE IS NO CERTIFICATE DATE, so those rows cannot be ordered and THE CURRENT RATING OF A
-- PROPERTY IS NOT ANSWERABLE FROM THIS TABLE. The source register has a lodgement date and
-- eighty more columns; this is a five-column extract of it published as GeoParquet, and the
-- date is not among the five. Treat `current_rating` as "a rating this property was given at
-- some point", count certificates rather than buildings, and go to the register itself at
-- epc.opendatacommunities.org if you need to know which one is in force.
--
-- POTENTIAL IS THE ASSESSOR'S MODEL, not a measurement: the grade the property would reach if
-- the recommended improvements were made. The gap between current and potential is a decent
-- proxy for how much work a building needs, and a poor proxy for how much work it will get.
ATTACH TABLE datasets.epc UUID 'd5c08c3e-1f08-5452-97e2-8d004907ea05'
(
    -- Unique Property Reference Number: the identifier Ordnance Survey and local government
    -- use for an addressable place. Not unique in this table - see above.
    uprn String,
    local_authority LowCardinality(String) COMMENT 'ONS district code, e.g. E07000223',
    local_authority_name LowCardinality(String),
    current_rating LowCardinality(String) COMMENT 'A (best) to G',
    potential_rating LowCardinality(String) COMMENT 'The grade after recommended improvements',
    lat Float64,
    lon Float64,
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * ((1 / 2) - ((log(tan(((least(greatest(lat, -85.0511), 85.0511) + 90) / 360) * pi())) / pi()) / 2)),
    INDEX idx_x mercator_x TYPE minmax,
    INDEX idx_y mercator_y TYPE minmax
)
ENGINE = MergeTree
-- No PARTITION BY. The local authority is what a partition key would have been - the source is
-- published one file per authority - so it goes at the front of the sort key instead, where it
-- prunes just as well and costs nothing.
ORDER BY (local_authority, uprn)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
