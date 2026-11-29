-- MSHA Area Samples: air samples taken at metal/non-metal mines since 2000 at a location rather than
-- on a person - the contaminant, its concentration, where it was taken and what action followed.
--
-- Source: https://arlweb.msha.gov/OpenGovernmentData/DataSets/AreaSamples.zip, replaced whole every
-- week. Column names are MSHA's own, lower-cased; the comments are MSHA's definition file for the
-- data set, verbatim. Codes and their descriptions are kept side by side as MSHA publishes them,
-- including its placeholders ('?', 'NO VALUE FOUND'). Dates are Date32 (MSHA has dates back to
-- 1900 and a few typed outside any plausible range, which load as NULL); every value is trimmed and
-- every line is UTF-8 - see msha/lib.sh for the encoding repair.
ATTACH TABLE datasets.msha_area_samples UUID '11ae7645-d42a-5cb9-a445-ae285ad81ecf'
(
    mine_id                  String COMMENT 'The mine id where the sample was taken. Use mine_id to join to the Mines table.',
    event_no                 String COMMENT 'Unique number identifying inspection (event) related to the sampling. Primary key to join to the Inspections table.',
    sample_no                String COMMENT 'Unique identifier for each sample. The format is yyyymmdd0ARNOseqSN: year, month, day, 0, AR Number, sequence number, subcomponent number.',
    sample_date              Nullable(Date32) COMMENT 'Date the sample was taken.',
    contaminant_cd           LowCardinality(String) COMMENT 'Code assigned to the substance or agent sampled.',
    contaminant_cd_desc      LowCardinality(String) COMMENT 'Description of the code assigned to the substance or agent sampled.',
    concentration            Nullable(Float64) COMMENT 'Concentration amount of the substance or agent sampled. Format ####.####.',
    sample_start_time        LowCardinality(String) COMMENT 'Sample start time using the 24-hour clock time.',
    sampling_instrument_cd   LowCardinality(String) COMMENT 'Code for the type of sampling instrument used.',
    sampling_instrument_desc LowCardinality(String) COMMENT 'Description of the code for the type of sampling instrument used.',
    area_sampled             LowCardinality(String) COMMENT 'Area of mine or mill where sample was taken.',
    location_cd              LowCardinality(String) COMMENT 'Code of level/area of mine that was sampled.',
    location_cd_desc         LowCardinality(String) COMMENT 'Description of the code of level/area of mine that was sampled.',
    miners_present           String COMMENT 'If miners were present during sampling, this field will contain an ''X''.',
    action_taken             LowCardinality(String) COMMENT 'Action resulting from analysis of sample.',
    action_taken_desc        LowCardinality(String) COMMENT 'C = Cit/Ord Issued; E = Exceeds PEL but not PEL X error factor; L = Exposure limit exceeded; N = No Action; T = CIT/ORD Terminated; X = Extended; ? = No Action.',
    contractor_id            LowCardinality(String) COMMENT 'Contractor ID if sampling was performed in the working area of a contractor operating at the mine.'
)
ENGINE = MergeTree
ORDER BY (mine_id, sample_no)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
