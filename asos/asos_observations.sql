-- Surface weather observations from US airports and military fields, 1940 to today.
--
-- The ASOS/AWOS network reports the sky at an airfield every hour, and more often when the
-- weather is changing: temperature, dew point, wind, pressure, visibility and precipitation,
-- as decoded from the METAR messages aviation runs on. Archived by the Iowa Environmental
-- Mesonet, which has been collecting them since the 1990s and has backfilled to 1940.
--
--     SELECT toYear(valid) AS y, round(avg(tmpc), 2) FROM datasets.asos_observations
--     WHERE station = 'ORD' AND tmpc IS NOT NULL GROUP BY y ORDER BY y
--
-- NULL MEANS THE SENSOR DID NOT REPORT, and that is most of this table. A station reports the
-- fields its instruments carry: gust only when there was one, p01m only when the hour was
-- metered, mslp only where a barometer is reduced to sea level. Every measurement is Nullable
-- and an average over a column is an average over the stations that report it, which is not
-- the same as an average over the network.
--
-- THE SAME READING APPEARS TWICE IN TWO UNITS, because METAR is an aviation format and the US
-- aviation world is imperial while the science is metric: tmpf/tmpc, dwpf/dwpc and p01i/p01m
-- are exact conversions of each other. Both are kept - they are the source's own columns, and
-- a column that is a linear function of its neighbour costs almost nothing once compressed.
--
-- UNITS ARE THE AVIATION ONES WHERE THERE IS NO METRIC TWIN. Wind speed is knots, altimeter is
-- inches of mercury, visibility is statute miles, sea level pressure is millibars.
--
-- SUB-MINUTE DUPLICATES ARE REAL. A station issues a routine hourly METAR and a SPECI when
-- conditions change sharply, so two rows a minute apart for one station are two observations,
-- not a double insert.
ATTACH TABLE datasets.asos_observations UUID '702ca4a5-af73-5ccc-92d4-f568e48d7b03'
(
    -- The ICAO-ish identifier the network uses: 'ORD', 'JFK', 'KSFO'. Joins asos_stations.
    station LowCardinality(String),
    -- DateTime64, NOT DateTime. A ClickHouse DateTime is a UInt32 of seconds since 1970 and
    -- this archive starts in 1940: loaded into a DateTime, every observation before the epoch
    -- wraps to the far end of the range. The first load did exactly that and came back
    -- claiming it began on 1970-01-01 and ran to 2106-02-07, with thirty years of the record
    -- silently folded on top of the rest. DateTime64(0) is the same whole-second resolution
    -- and reaches back to 1900.
    valid DateTime64(0) COMMENT 'Observation time, UTC',
    tmpf Nullable(Float32) COMMENT 'Air temperature, degrees Fahrenheit',
    tmpc Nullable(Float32) COMMENT 'Air temperature, degrees Celsius',
    dwpf Nullable(Float32) COMMENT 'Dew point, degrees Fahrenheit',
    dwpc Nullable(Float32) COMMENT 'Dew point, degrees Celsius',
    relh Nullable(Float32) COMMENT 'Relative humidity, percent',
    drct Nullable(Float32) COMMENT 'Wind direction, degrees from true north',
    sknt Nullable(Float32) COMMENT 'Wind speed, knots',
    gust Nullable(Float32) COMMENT 'Wind gust, knots; NULL when no gust was reported',
    alti Nullable(Float32) COMMENT 'Altimeter setting, inches of mercury',
    mslp Nullable(Float32) COMMENT 'Sea level pressure, millibars',
    vsby Nullable(Float32) COMMENT 'Visibility, statute miles',
    p01i Nullable(Float32) COMMENT 'Precipitation in the hour, inches',
    p01m Nullable(Float32) COMMENT 'Precipitation in the hour, millimetres'
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on
-- a disk that manages a few object operations a second, and parts never merge across a
-- partition boundary - so the column that would have been the partition key goes at the front
-- of the sort key instead, where it prunes just as well and costs nothing.
-- By station then time, as noaa and tw_weather are: a weather question is almost always about
-- one place over a stretch of years.
ORDER BY (station, valid)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
