-- The FAA's aircraft model code book (ACFTREF): what `aircraft_model_code` in faa_aircraft and
-- faa_deregistered means - manufacturer, model and series, seats, engines, weight class.
--
-- The code is three characters of manufacturer, two of model and two of series. Amateur-built
-- aircraft get a code per builder, which is why there are ninety thousand of them.
--
-- FAA Aircraft Registry, Releasable Aircraft Database. Public domain (work of the US government).
ATTACH TABLE datasets.faa_aircraft_models UUID '90da810c-9a13-546b-a81e-4b82d81ae267'
(
    code String COMMENT 'Manufacturer (3), model (2) and series (2)',
    manufacturer String,
    model String,
    aircraft_type LowCardinality(String),
    engine_type LowCardinality(String),
    category LowCardinality(String) COMMENT 'Land, Sea or Amphibian',
    builder_certification LowCardinality(String) COMMENT 'Type certificated, Not type certificated or Light sport',
    engines Nullable(UInt8),
    seats Nullable(UInt16),
    weight_class LowCardinality(String) COMMENT 'CLASS 1 up to 12,499 lb, CLASS 2 to 19,999, CLASS 3 20,000 and over, CLASS 4 UAV up to 55',
    cruising_speed_mph Nullable(UInt16) COMMENT 'Not given for most models',
    tc_data_sheet String COMMENT 'Type certificate data sheet',
    tc_data_holder String COMMENT 'Type certificate holder'
)
ENGINE = MergeTree
ORDER BY code
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
