-- openFDA device/covid19serology: results of the independent evaluation of COVID-19 antibody tests, one row per test and sample.
ATTACH TABLE datasets.openfda_covid_serology UUID '68fd4a2e-44f5-54e2-8594-514a3e30fec3'
(
    manufacturer LowCardinality(String) COMMENT 'Name of manufacturer or company that makes this product',
    device LowCardinality(String) COMMENT 'This is the proprietary name, or trade name, of the cleared device',
    evaluation_id LowCardinality(String) COMMENT 'The unique identifier for each evaluation',
    sample_no LowCardinality(String) COMMENT 'The sequence in which the sample was tested',
    igg_agree LowCardinality(String) COMMENT 'Agreement between igg_result and igg_truth',
    sample_id LowCardinality(String) COMMENT 'The unique ID of the sample in the panel',
    igm_result LowCardinality(String) COMMENT 'The test result for qualitative detection of IgM antibodies',
    pan_titer LowCardinality(String) COMMENT 'The CDC spike titer for Pan-Ig in the sample',
    `type` LowCardinality(String) COMMENT 'The sample material',
    lot_number LowCardinality(String) COMMENT 'The manufacturer''s unique identification of the lot(s) from which the tested devices were drawn',
    igm_igg_agree LowCardinality(String) COMMENT 'Agreement between igm_igg_result and antibody_truth',
    antibody_truth LowCardinality(String) COMMENT 'The true qualitative antibody presence result',
    pan_agree LowCardinality(String) COMMENT 'Agreement between pan_result and antibody_truth',
    panel LowCardinality(String) COMMENT 'The testing program''s unique identification of the panel of clinical samples against which the devices were tested',
    igm_truth LowCardinality(String) COMMENT 'The true qualitative IgM result',
    date_performed Nullable(Date32) COMMENT 'This is the date the test was performed',
    group LowCardinality(String) COMMENT 'Describes the portion of the panel the sample was from',
    days_from_symptom LowCardinality(String) COMMENT 'Days from symptom onset to blood collection',
    igm_iga_result LowCardinality(String) COMMENT 'The test result for qualitative detection of (IgM / IgA) combined antibodies',
    igm_iga_agree LowCardinality(String) COMMENT 'Agreement between igm_iga_result and antibody_truth',
    antibody_agree LowCardinality(String) COMMENT 'Agreement between all antibody results and antibody_truth',
    igm_agree LowCardinality(String) COMMENT 'Agreement between igm_result and igm_truth',
    control LowCardinality(String) COMMENT 'The result of the control line on the test',
    igg_titer LowCardinality(String) COMMENT 'The CDC spike titer for IgG in the sample',
    igm_igg_result LowCardinality(String) COMMENT 'The test result for qualitative detection of (IgM / IgG) combined antibodies',
    igg_result LowCardinality(String) COMMENT 'The test result for qualitative detection of IgG antibodies',
    iga_result LowCardinality(String) COMMENT 'The test result for qualitative detection of IgA antibodies',
    pan_result LowCardinality(String) COMMENT 'The test result for qualitative detection of Pan-Ig antibodies',
    igg_truth LowCardinality(String) COMMENT 'The true qualitative IgG result',
    iga_agree LowCardinality(String) COMMENT 'Agreement between iga_result and antibody_truth',
    igm_titer LowCardinality(String) COMMENT 'The CDC spike titer for IgM in the sample'
)
ENGINE = MergeTree
ORDER BY (manufacturer, device, evaluation_id, sample_no)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
