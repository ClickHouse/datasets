-- MSHA Quartz Samples (coal): the quartz analysis of coal mine dust samples since 2000 - quartz
-- percentage and micrograms by cassette. Links to msha_coal_dust_samples by cassette number and to
-- msha_mines by mine_id. The miner is identified only by an internal number.
--
-- Source: https://arlweb.msha.gov/OpenGovernmentData/DataSets/QuartzSamples.zip, replaced whole every
-- week. Column names are MSHA's own, lower-cased; the comments are MSHA's definition file for the
-- data set, verbatim. Codes and their descriptions are kept side by side as MSHA publishes them,
-- including its placeholders ('?', 'NO VALUE FOUND'). Dates are Date32 (MSHA has dates back to
-- 1900 and a few typed outside any plausible range, which load as NULL); every value is trimmed and
-- every line is UTF-8 - see msha/lib.sh for the encoding repair.
ATTACH TABLE datasets.msha_quartz_samples UUID 'a71d4180-97fd-5569-b112-804dded54ca5'
(
    cassette_no       String COMMENT 'The cassette number is supplied by the manufacturer and must correspond to the number on the filter cassette bearing the identical serial number. Cassette number and Laboratory number create a primary key for this file.',
    laboratory_no     String COMMENT 'Laboratory number where the samples were sent and processed. Cassette number and Laboratory number create a primary key for this file.',
    entity_no         LowCardinality(String) COMMENT 'Number assigned by the district which identifies the area being sampled.',
    mine_id           String COMMENT 'Identification number assigned to the mine operation by MSHA. Use mine id to join to Mines table.',
    miner_no          LowCardinality(String) COMMENT 'The miner''s personal identifier.',
    occupation_code   LowCardinality(String) COMMENT 'The occupation code the mine operator uses to identify each sample collected.',
    occ_code_desc     LowCardinality(String) COMMENT 'The description of the occupation code.',
    last_process_dt   Nullable(Date32) COMMENT 'Process date of the last action.',
    quartz_pct        Nullable(Float64) COMMENT 'Percentage of quartz found in a sample. Format is ##.#.',
    analysis_dt       Nullable(Date32) COMMENT 'Date the sample was analyzed by the laboratory.',
    sample_dt         Nullable(Date32) COMMENT 'Date the quartz sample was taken.',
    sample_type       LowCardinality(String) COMMENT 'The number identifying the type of sample collected.',
    sample_type_desc  LowCardinality(String) COMMENT 'Description of the sample type code: 0-Invalid; 1-Designated Occ; 2-Non-Designated Occ; 3-Designated Area; 4-Designated work position; 5-Part 90 miner; 6-Nondesignated Area; 7-Intake Air; 8-Nondesignated work position; 9-Control Filter; ?-Sample type not found.',
    sample_start_time LowCardinality(String) COMMENT 'Sample start time using the 24-hour clock time.',
    survey_type       LowCardinality(String) COMMENT 'Shows the purpose of the sample taken: A, B, C, D, ?.',
    survey_type_desc  LowCardinality(String) COMMENT 'Description of the survey type code: A-MSHA; B-6 Month; C-Operator First Optional; D-Operator Second Optional; ?-Survey Type Unknown.',
    void_code         LowCardinality(String) COMMENT 'Code assigned by MSHA indicating the reason why the sample is not valid.',
    void_cd_desc      LowCardinality(String) COMMENT 'Description of the void code.',
    quartz_micrograms Nullable(Int64) COMMENT 'Quartz Concentration Micrograms per Cubic Meter (mcq/m3).'
)
ENGINE = MergeTree
ORDER BY (mine_id, cassette_no)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
