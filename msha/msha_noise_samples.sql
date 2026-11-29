-- MSHA Noise Samples: noise surveys since 2000 - the dose against the 85 dBA action level and the
-- 90 dBA permissible exposure limit, the hearing protection in use (cap, muff, plug), the machine,
-- the occupation, and whether a violation followed. form_no and survey_no together are the key.
--
-- Source: https://arlweb.msha.gov/OpenGovernmentData/DataSets/NoiseSamples.zip, replaced whole every
-- week. Column names are MSHA's own, lower-cased; the comments are MSHA's definition file for the
-- data set, verbatim. Codes and their descriptions are kept side by side as MSHA publishes them,
-- including its placeholders ('?', 'NO VALUE FOUND'). Dates are Date32 (MSHA has dates back to
-- 1900 and a few typed outside any plausible range, which load as NULL); every value is trimmed and
-- every line is UTF-8 - see msha/lib.sh for the encoding repair.
ATTACH TABLE datasets.msha_noise_samples UUID 'f824f894-f52c-5945-8bc4-ef91d158d98e'
(
    mine_id            String COMMENT 'The mine id where the sample was taken. Use mine_id to join to the Mines table.',
    event_no           String COMMENT 'Unique number identifying inspection (event) related to the sampling. Primary key to join to the Inspections table.',
    violation_no       String COMMENT 'Violation number assigned if issued during the inspection.',
    form_no            String COMMENT 'Noise form number is the printed serial number of the noise Form 2000-84. This number and the survey sample number provide a unique id for the file.',
    survey_no          LowCardinality(String) COMMENT 'Survey sample number is the printed serial number of the noise Form 2000-84. This number and the survey sample number provide a unique id for the file.',
    survey_date        Nullable(Date32) COMMENT 'The date of survey. This date must be the same for all noise surveys documented on the same Form 2000-84.',
    start_time         LowCardinality(String) COMMENT 'Survey start time using the 24-hour clock time.',
    instrument_no      String COMMENT 'Instrument property number.',
    calibrator_no      String COMMENT 'Calibrator property number. This field may contain null values.',
    calibration_before LowCardinality(String) COMMENT 'Calibration check before survey. It contains either ''Y'' or ''N''.',
    calibration_after  LowCardinality(String) COMMENT 'Calibration check after survey. It contains either ''Y'' or ''N''.',
    hcp_indicator      LowCardinality(String) COMMENT 'Enrolled in HCP indicator. It contains either ''Y'' or ''N''.',
    machine_cd         LowCardinality(String) COMMENT 'Instrument property number. This field may contain spaces.',
    manufacturer_cd    LowCardinality(String) COMMENT 'Manufacturer''s code is entered on MSHA Form 2000-84. This field may contain spaces.',
    mmu_areas          LowCardinality(String) COMMENT 'The MMU/DA/DWP identification number and additional codes assigned to the section, entity or surface area(s) where the survey was conducted.',
    occupation_cd      LowCardinality(String) COMMENT 'The MSHA code that best describes the duties performed during the survey period.',
    occupation_cd_desc LowCardinality(String) COMMENT 'Description of the duties performed during the survey period.',
    p_code             LowCardinality(String) COMMENT 'Mine operator equipment code. P-Codes may be issued to a mine operator where MSHA has determined that a piece of equipment cannot be brought into compliance with the noise standards.',
    php_cap            LowCardinality(String) COMMENT 'Cap hearing protective device type. It contains either ''Y'' or ''N''.',
    php_muff           LowCardinality(String) COMMENT 'Muff hearing protective device type. It contains either ''Y'' or ''N''.',
    php_plug           LowCardinality(String) COMMENT 'Plug hearing protective device type. It contains either ''Y'' or ''N''.',
    survey_type        LowCardinality(String) COMMENT 'Indicates whether the noise survey is an initial survey (I) or a follow-up (F) survey.',
    total_survey_time  Nullable(Int64) COMMENT 'The total survey time in minutes for each survey conducted.',
    act_dose_85        Nullable(Int64) COMMENT 'Percentage of noise exposure at the 85 dBA action level from dosimeter I.',
    pel_dose_90        Nullable(Int64) COMMENT 'Percentage of noise exposure at the 90 dBA permissible exposure level from Dosimeter II.',
    pel_max_90         Nullable(Int64) COMMENT 'The noise exposure at the 90 dBA permissible exposure level from Dosimeter II.',
    ucl_117_db         Nullable(Int64) COMMENT 'The duration of exposure in whole minutes for noise above 117 dB.',
    survey_prod_tons   Nullable(Int64) COMMENT 'Raw production in tons for the survey period.',
    contractor_id      LowCardinality(String) COMMENT 'Contractor ID if sampling was performed in the working area of a contractor operating at the mine.'
)
ENGINE = MergeTree
ORDER BY (mine_id, form_no, survey_no)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
