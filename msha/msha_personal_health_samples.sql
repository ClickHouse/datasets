-- MSHA Personal Health Samples: exposure samples taken on miners at metal/non-metal mines since
-- 2000 - contaminant, concentration, the exposure limit and the ratio of the two (c_over_e > 1 is an
-- overexposure), protection used, the job and the action taken. No miner is identified.
--
-- Source: https://arlweb.msha.gov/OpenGovernmentData/DataSets/PersonalHealthSamples.zip, replaced whole every
-- week. Column names are MSHA's own, lower-cased; the comments are MSHA's definition file for the
-- data set, verbatim. Codes and their descriptions are kept side by side as MSHA publishes them,
-- including its placeholders ('?', 'NO VALUE FOUND'). Dates are Date32 (MSHA has dates back to
-- 1900 and a few typed outside any plausible range, which load as NULL); every value is trimmed and
-- every line is UTF-8 - see msha/lib.sh for the encoding repair.
ATTACH TABLE datasets.msha_personal_health_samples UUID 'a374b7fc-9e21-5d72-8485-d5381f84e1ff'
(
    mine_id                  String COMMENT 'The mine id where the sample was taken. Use mine_id to join to the Mines table for additional information.',
    event_no                 String COMMENT 'Unique number identifying inspection (event) related to the sampling. Primary key to join to the Inspections and table.',
    sample_no                String COMMENT 'Unique identifier for each sample. The format is yyyymmdd0ARNOseqSN: year, month, day, 0, AR Number, sequence number, subcomponent number.',
    sample_date              Nullable(Date32) COMMENT 'Date the sample was taken.',
    contaminant_cd           LowCardinality(String) COMMENT 'Code assigned to the substance or agent sampled.',
    contaminant_desc         LowCardinality(String) COMMENT 'Description of the code assigned to the substance or agent sampled.',
    concentration            Nullable(Float64) COMMENT 'Concentration amount of substance or agent sampled. Format is ####.##.',
    exposure_limit           Nullable(Float64) COMMENT 'Permissable exposure limit for the contaminant being sampled. Format is ####.##.',
    c_over_e                 Nullable(Float64) COMMENT 'Results obtained by dividing concentration by the exposure limit and rounded to the nearest hundredth. Format is ##.##.',
    protection_used          LowCardinality(String) COMMENT 'Personal protective device or equipment used (Y) or not used (N) during sampling. In the historical records, (X) represents equipment used and (space) represents equipment not used.',
    sampling_instrument_cd   LowCardinality(String) COMMENT 'Code indicating the sampling instrument used.',
    sampling_instrument_desc LowCardinality(String) COMMENT 'Descriptions of the code indicating the sampling instrument used.',
    short_term_exposure      LowCardinality(String) COMMENT 'Short-term exposure (X) as distinguished from a full-shift sample (space or null).',
    action_taken             LowCardinality(String) COMMENT 'Action as a result of analysis of sample.',
    action_taken_desc        LowCardinality(String) COMMENT 'C = Cit/Ord Issued; P = Infeasible controls; T = Cit/Ord Term; D = Overexp of 551/553, 555; E = Exceeds Pel but not PEL X error factor; L = Exposure limit exceeded; H = Noise exp exceeded (not PEL); etc.',
    location_cd              LowCardinality(String) COMMENT 'Code that indicates the work area of the mine employee during sampling.',
    location_cd_desc         LowCardinality(String) COMMENT 'Description of the location code of the mine employee during sampling.',
    job_cd                   LowCardinality(String) COMMENT 'Code denoting the occupation of the mine employee sampled.',
    job_cd_desc              LowCardinality(String) COMMENT 'Description of the occupation of the mine employee sampled.',
    contractor_id            LowCardinality(String) COMMENT 'Contractor ID if sampling was performed in the working area of a contractor operating at the mine.'
)
ENGINE = MergeTree
ORDER BY (mine_id, sample_no)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
