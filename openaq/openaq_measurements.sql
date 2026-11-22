-- OpenAQ: air quality measurements from government reference monitors, research-grade and low-cost
-- sensors around the world since 2015, as published in OpenAQ's open archive on AWS. One row per
-- sensor per reported time; a location carries one sensor per parameter it measures.
--
-- ReplacingMergeTree on the natural key because the source patches files after the fact - its own
-- documentation says so - and the loader reloads a file whose Last-Modified has moved. The newer
-- file wins (file_time is the version), so a reload, or a load repeated after a crash, supersedes
-- rather than duplicates. Until the merge happens a reloaded hour is counted twice; FINAL is exact.
ATTACH TABLE datasets.openaq_measurements UUID 'b3a0dc7f-716b-51b4-b002-289e45cc6832'
(
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((least(greatest(lat, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    parameter LowCardinality(String) COMMENT 'What is measured: pm25, pm10, pm1, o3, no2, so2, co, bc, temperature, relativehumidity, um003 (particle count) and others',
    location_id UInt32 COMMENT 'openaq_locations.id',
    sensor_id UInt32 COMMENT 'One sensor measures one parameter at one location',
    datetime DateTime('UTC') COMMENT 'The reported time, converted from the local time with offset that the source publishes',
    utc_offset Int16 COMMENT 'Minutes; the local clock time at the location is datetime + utc_offset',
    value Float64 COMMENT 'In units; as reported, not quality-controlled - negative concentrations and sentinel values occur',
    units LowCardinality(String) COMMENT 'µg/m³, ppm, ppb, c (degrees Celsius), %, particles/cm³ and others',
    location String COMMENT 'The location name as published in the file',
    lat Float64,
    lon Float64,
    file_time DateTime COMMENT 'Last-Modified of the archive file the row came from; the newest version of a patched file wins'
)
ENGINE = ReplacingMergeTree(file_time)
ORDER BY (parameter, location_id, sensor_id, datetime)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
