-- Every cancelled US registration the FAA still lists: the DEREG file, one row per cancellation.
--
-- An N-number is reused, so one n_number has many rows - N1 alone has twenty-odd, back to the
-- 1930s - and one airframe that changed number appears under each. `cancel_date` is when the
-- registration ended and `export_country` where the aircraft went, when it left the register by
-- export. Unlike faa_aircraft this file also carries the physical address beside the mailing one.
--
-- FAA Aircraft Registry, Releasable Aircraft Database. Public domain (work of the US government).
ATTACH TABLE datasets.faa_deregistered UUID 'a2784317-3514-51bb-a651-53fa29e21b0a'
(
    n_number String COMMENT 'Registration number without the leading N',
    registration String COMMENT 'N followed by n_number',
    serial_number String,
    aircraft_model_code LowCardinality(String) COMMENT 'Joins faa_aircraft_models.code',
    status_code LowCardinality(String) COMMENT 'Status of the registration when it was cancelled',
    registrant_name String,
    street String,
    street2 String,
    city String,
    state LowCardinality(String),
    zip_code String,
    engine_model_code LowCardinality(String) COMMENT 'Joins faa_engines.code',
    year_manufactured Nullable(UInt16),
    certification String,
    airworthiness_class LowCardinality(String),
    region LowCardinality(String),
    county_code LowCardinality(String),
    country LowCardinality(String),
    airworthiness_date Nullable(Date32),
    cancel_date Nullable(Date32),
    mode_s_code String COMMENT 'Mode S address in octal',
    registrant_type LowCardinality(String),
    export_country LowCardinality(String) COMMENT 'Where the aircraft was exported to, by name',
    last_action_date Nullable(Date32),
    certificate_issue_date Nullable(Date32),
    physical_street String,
    physical_street2 String,
    physical_city String,
    physical_state LowCardinality(String),
    physical_zip_code String,
    physical_county_code LowCardinality(String),
    physical_country LowCardinality(String),
    other_names Array(String),
    kit_manufacturer String,
    kit_model String,
    icao24 String COMMENT 'Mode S address as six lower-case hex digits'
)
ENGINE = MergeTree
ORDER BY (n_number, serial_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
