-- Taiwan historical weather observations, 1896-2023, one row per station and observation time.
ATTACH TABLE datasets.tw_weather UUID '11a3add0-8c23-5329-9fda-acc2c0d8c69c'
(
    StationId LowCardinality(String),
    MeasuredDate DateTime,
    StnPres Nullable(Float32) COMMENT 'Station pressure, hPa',
    SeaPres Nullable(Float32) COMMENT 'Sea level pressure, hPa',
    Tx Nullable(Float32) COMMENT 'Temperature, C',
    Td Nullable(Float32) COMMENT 'Dew point temperature, C',
    RH Nullable(Float32) COMMENT 'Relative humidity, %',
    WS Nullable(Float32) COMMENT 'Wind speed, m/s',
    WD Nullable(Float32) COMMENT 'Wind direction, degrees',
    WSGust Nullable(Float32),
    WDGust Nullable(Float32),
    Precp Nullable(Float32) COMMENT 'Precipitation, mm',
    PrecpHour Nullable(Float32),
    SunShine Nullable(Float32),
    GloblRad Nullable(Float32),
    TxSoil0cm Nullable(Float32),
    TxSoil5cm Nullable(Float32),
    TxSoil10cm Nullable(Float32),
    TxSoil20cm Nullable(Float32),
    TxSoil50cm Nullable(Float32),
    TxSoil100cm Nullable(Float32),
    TxSoil30cm Nullable(Float32),
    TxSoil200cm Nullable(Float32),
    TxSoil300cm Nullable(Float32),
    TxSoil500cm Nullable(Float32),
    VaporPressure Nullable(Float32),
    UVI Nullable(Float32),
    CloudAmount Nullable(Float32),
    EvapA Nullable(Float32),
    Visb Nullable(Float32)
)
ENGINE = MergeTree
ORDER BY (StationId, MeasuredDate)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
