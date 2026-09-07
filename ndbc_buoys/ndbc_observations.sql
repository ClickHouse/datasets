-- Standard meteorological observations from the NOAA National Data Buoy Center: every station-year of
-- the historical archive. Sub-hourly since the 2000s, hourly before that. Missing values are NULL - the
-- archive writes them as 99, 999 or 9999 depending on the column, and those are not measurements.
ATTACH TABLE datasets.ndbc_observations UUID '49f566cf-4029-5238-97f5-162122aaca3b'
(
    station LowCardinality(String),
    time DateTime,
    wind_dir Nullable(UInt16),          -- degrees clockwise from true north
    wind_speed Nullable(Float32),       -- m/s, averaged over the reporting period
    gust Nullable(Float32),             -- m/s, peak 5 or 8 second gust
    wave_height Nullable(Float32),      -- m, significant wave height
    dominant_period Nullable(Float32),  -- s, period with the most energy
    average_period Nullable(Float32),   -- s
    wave_dir Nullable(UInt16),          -- degrees, direction of the dominant period waves
    pressure Nullable(Float32),         -- hPa, at sea level
    air_temp Nullable(Float32),         -- degrees C
    water_temp Nullable(Float32),       -- degrees C
    dew_point Nullable(Float32),        -- degrees C
    visibility Nullable(Float32),       -- nautical miles
    tide Nullable(Float32)              -- ft above mean lower low water
)
ENGINE = MergeTree
ORDER BY (station, time)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 21600;
