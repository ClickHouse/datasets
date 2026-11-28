-- Every aircraft on the US civil register: the FAA's MASTER file, one row per registration
-- (N-number), as published that day.
--
-- `icao24` is the aircraft's Mode S transponder address in the form ADS-B receivers report it -
-- six lower-case hex digits - so it joins straight onto `planes.icao` in the adsb dataset:
--
--     SELECT registrant_type, uniqExact(icao) FROM planes
--     JOIN faa_aircraft ON faa_aircraft.icao24 = planes.icao
--     WHERE date = '2026-11-18' GROUP BY registrant_type
--
-- The codes are decoded from ardata.pdf into words for `registrant_type`, `aircraft_type`,
-- `engine_type`, `airworthiness_class` and `region`; `status_code` and `certification` stay as
-- the FAA writes them, and the README has their meanings. A code the documentation does not list
-- is kept as itself. Owners who asked under 49 U.S.C. 44114(b) for their name and address to be
-- withheld keep their row with those fields blank - about 3,700 valid registrations in 2026-11.
--
-- FAA Aircraft Registry, Releasable Aircraft Database. Public domain (work of the US government).
ATTACH TABLE datasets.faa_aircraft UUID '217fb2de-8329-5d53-8ad2-7b5e4ee4978c'
(
    n_number String COMMENT 'Registration number without the leading N',
    registration String COMMENT 'The registration as painted and as ADS-B reports it: N followed by n_number',
    serial_number String,
    aircraft_model_code LowCardinality(String) COMMENT 'Joins faa_aircraft_models.code (manufacturer, model, series)',
    engine_model_code LowCardinality(String) COMMENT 'Joins faa_engines.code',
    year_manufactured Nullable(UInt16),
    registrant_type LowCardinality(String) COMMENT 'Individual, Partnership, Corporation, Co-Owned, Government, LLC, Non-Citizen Corporation, Non-Citizen Co-Owned',
    registrant_name String COMMENT 'The first registrant on the application',
    street String,
    street2 String,
    city String,
    state LowCardinality(String),
    zip_code String,
    region LowCardinality(String) COMMENT 'FAA region of the mailing address',
    county_code LowCardinality(String),
    country LowCardinality(String) COMMENT 'Two-letter country code of the mailing address',
    last_action_date Nullable(Date32),
    certificate_issue_date Nullable(Date32),
    certification String COMMENT 'Airworthiness class (first character) and approved operation codes, as written',
    airworthiness_class LowCardinality(String),
    aircraft_type LowCardinality(String),
    engine_type LowCardinality(String),
    status_code LowCardinality(String) COMMENT 'V is a valid registration; the README lists the rest',
    mode_s_code String COMMENT 'Mode S address in octal, as the FAA also gives it',
    fractional_owner Bool,
    airworthiness_date Nullable(Date32),
    other_names Array(String) COMMENT 'Co-owners or partners, up to five',
    expiration_date Nullable(Date32) COMMENT 'When the registration expires',
    unique_id String COMMENT 'The FAA''s own identifier of the aircraft record',
    kit_manufacturer String,
    kit_model String,
    icao24 String COMMENT 'Mode S address as six lower-case hex digits, the form of planes.icao'
)
ENGINE = MergeTree
ORDER BY n_number
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
