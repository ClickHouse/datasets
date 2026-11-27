-- The filling stations behind fr_fuel_prices, as each yearly archive described them: 238,556
-- rows for 19,511 stations over twenty years, about 15,000 of them reporting today.
--
-- One row per (station, year). Each yearly file describes every station that reported in that
-- year with its attributes at the time the file was written, so a station that moved, was
-- renamed or added a car wash shows that in successive years. For the current description:
--
--     SELECT * FROM datasets.fr_fuel_prices_stations
--     WHERE year = (SELECT max(year) FROM datasets.fr_fuel_prices_stations)
--
-- The source gives coordinates as degrees times 100,000 (PTV_GEODESIE); they are divided out
-- here. A few dozen are wrong in the source - a latitude of 62 degrees, a longitude of 55 - and
-- are kept; 69 stations have none at all. Overseas departments (971-976) are included.
--
-- The source has no brand or station name. Opening hours came in two shapes: until 2016 a single
-- daily range with the days it does not apply (`open_from`, `open_to`, `closed_days`); from 2017
-- a week of slots (`hours`) and a flag for a 24-hour card machine.
--
-- Ministère de l'Économie, prix-carburants.gouv.fr, Licence Ouverte / Open Licence 2.0.
ATTACH TABLE datasets.fr_fuel_prices_stations UUID 'b9950d5e-2264-57f0-a9d8-d602c77d60ae'
(
    station_id UInt32,
    year UInt16 COMMENT 'The yearly archive this description comes from',
    latitude Nullable(Float64) COMMENT 'Degrees; the source''s PTV_GEODESIE value divided by 100000',
    longitude Nullable(Float64),
    postcode LowCardinality(String),
    city String,
    address String,
    road_type LowCardinality(String) COMMENT 'R: ordinary road, A: motorway (autoroute), N: not stated',
    services Array(LowCardinality(String)) COMMENT 'As the station listed them, in French',
    open_from String COMMENT 'Until 2016: daily opening time, HH:MM',
    open_to String COMMENT 'Until 2016: daily closing time, HH:MM',
    closed_days Array(LowCardinality(String)) COMMENT 'Until 2016: the days the range does not apply, in French',
    automat_24_24 UInt8 COMMENT 'From 2017: 1 if a card-operated pump works around the clock',
    hours Array(Tuple(day UInt8, closed UInt8, opens String, closes String)) COMMENT 'From 2017: one entry per day and slot; day 1 is Monday; times HH:MM'
)
ENGINE = MergeTree
ORDER BY (station_id, year)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
