-- MSHA Coal Dust Samples: every operator and inspector respirable coal dust sample since 2000 -
-- about 3 million gravimetric samples (cassettes weighed before and after) and, since February 2016,
-- the operators' Continuous Personal Dust Monitor (CPDM) samples. Concentration in mg/m3, the sample
-- type, the occupation or area sampled, whether it was voided and why, and the single-sample and
-- averaged excessive concentration values (ECV) the 2014 dust rule uses.
--
-- MSHA's file uses short column names (CASS_NUM, SMP_TAKEN_DT, CONC) that its definition file does
-- not (CASSETTE_NO, SAMPLE_TAKEN_DT, CONCENTRATION); the file's names are kept. cass_num is empty for
-- CPDM samples, whose key is smp_cpdm_file_name instead.
--
-- Source: https://arlweb.msha.gov/OpenGovernmentData/DataSets/CoalDustSamples.zip, replaced whole every
-- week. Column names are MSHA's own, lower-cased; the comments are MSHA's definition file for the
-- data set, verbatim. Codes and their descriptions are kept side by side as MSHA publishes them,
-- including its placeholders ('?', 'NO VALUE FOUND'). Dates are Date32 (MSHA has dates back to
-- 1900 and a few typed outside any plausible range, which load as NULL); every value is trimmed and
-- every line is UTF-8 - see msha/lib.sh for the encoding repair.
ATTACH TABLE datasets.msha_coal_dust_samples UUID 'a5a669a8-c4ac-575c-9f3e-ad1aab41573b'
(
    cass_num              String COMMENT 'For gravimetric samples, the cassette number is supplied by the manufacturer and must correspond to the number on the filter cassette bearing the identical serial number. It will be blank for CPDM samples. Use Device Type Code to identify each sample type.',
    insp_ind              LowCardinality(String) COMMENT '''Y'' = inspector sample. ''N'' = operator sample.',
    smp_taken_dt          Nullable(Date32) COMMENT 'The date the sample was taken.',
    init_wt               Nullable(Float64) COMMENT 'Initial weight of the cassette before the sample is taken. Format is ###.###.',
    final_wt              Nullable(Float64) COMMENT 'Final weight of the cassette after the sample is taken. Format is ###.###.',
    conc                  Nullable(Float64) COMMENT 'Concentration of dust to which miners are exposed. Format is ##.###.',
    smp_type_cd           LowCardinality(String) COMMENT 'The number identifying the type of sample collected: (0) Invalid, (1) DO, (2) NDO, (3) DA, (4) DWP, (5) Pt90 Miner, (6) NDA, (7) Intake Air, (8) NDWP, (9) Control Filter, (?) Not Found',
    smp_type_cd_desc      LowCardinality(String) COMMENT 'Description of the sample type code.',
    smp_use_cd            LowCardinality(String) COMMENT 'Sample usage code.',
    smp_use_cd_desc       LowCardinality(String) COMMENT 'Description of the sample usage code.',
    smp_time              Nullable(Int64) COMMENT 'The actual elapsed time in minutes between when the pump was started and when the pump was turned off. The total time cannot be more than 495 minutes or the sample will be voided. Also the time cannot be less than 360 minutes unless that is the normal length of the shift or the Administrator for CMS&H has granted written permission to do so.',
    void_cd               String COMMENT 'If an inspector recommends that a sample be voided, the appropriate void code is entered in the "Void Code" box located in the lower right-hand portion of the dust data card.',
    void_cd_desc          LowCardinality(String) COMMENT 'Description of the void code.',
    entity_num            String COMMENT 'Number assigned by district which identifies the area being sampled.',
    type_entity           LowCardinality(String) COMMENT 'Type of sampling entity: (D) Designated Area; (I) Intake Air Designated Area; (M) MMU (Designated Occ.), (N) MMU (Non-Designated Occ.), (P) Pt 90 Miner, (R ) Roof Bolter Designated Area, (S) Designated Work Position',
    type_entity_cd_desc   LowCardinality(String) COMMENT 'Description of the type of entity.',
    mine_id               String COMMENT 'The mine id where the sample was taken. Use mine_id to join to the Mines table.',
    insp_type_mine        LowCardinality(String) COMMENT 'One-character code from the Legal ID (LID) form: (F) Facility, (S) Surface, (U) Underground.',
    insp_office           LowCardinality(String) COMMENT 'The inspecting office code.',
    insp_meth_mining      LowCardinality(String) COMMENT 'Method of mining code.',
    meth_mine_type_desc   LowCardinality(String) COMMENT 'Mining method description.',
    occ_cd                LowCardinality(String) COMMENT 'The occupation code the mine operator will use to identify each sample collected.',
    occ_cd_desc           LowCardinality(String) COMMENT 'The description of the occupation code the mine operator will use to identify each sample collected.',
    tons                  Nullable(Int64) COMMENT 'Tons of material produced. This item is required for samples taken on MMU''s only.',
    sample_entity_type_cd LowCardinality(String) COMMENT 'The entity type code for this sample.',
    single_sample_ecv     Nullable(Float64) COMMENT 'Threshold that indicates with 95% confidence that a single gravimetric or CPDM sample has exceeded the applicable standard.',
    average_5_ecv         Nullable(Float64) COMMENT 'Threshold that indicates with 95% confidence that an average of 5 gravimetric or CPDM samples has exceeded the applicable standard.',
    average_15_ecv        Nullable(Float64) COMMENT 'Threshold that indicates with 95% confidence that an average of 15 gravimetric or CPDM samples has exceeded the applicable standard.',
    device_type_cd        LowCardinality(String) COMMENT 'Describes the type of sample: CMDPSU for gravimetric samples and CPDM for Continuous Personal Dust Monitor.',
    smp_cpdm_file_name    String COMMENT 'Identifier for CPDM samples. Made up of sample start date (YYYYMMDD) + sample end time (TTT) + serial number (###########) + mine ID (#######).'
)
ENGINE = MergeTree
ORDER BY (mine_id, cass_num)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
