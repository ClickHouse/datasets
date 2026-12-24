-- openFDA drug/event: FAERS, one row per report of an adverse drug event, at its newest version.
ATTACH TABLE datasets.openfda_drug_events UUID '4918f35b-3bf1-5ed1-9190-457921aac0bc'
(
    safety_report_id String COMMENT 'safetyreportid. Reports from before September 2012 have a number with a check digit after a dash, the later ones a case number: the two overlap without the dash',
    version UInt16 COMMENT 'safetyreportversion: only the newest version of a report is published',
    receive_date Nullable(Date32) COMMENT 'receivedate: when FDA first received the report',
    receipt_date Nullable(Date32) COMMENT 'receiptdate: when FDA received its newest version',
    transmission_date Nullable(Date32) COMMENT 'transmissiondate: when the record was created, usually the end of a quarter',
    report_type LowCardinality(String) COMMENT 'reporttype: who found the event, such as Spontaneous or Report from study',
    primary_source_country LowCardinality(String) COMMENT 'primarysourcecountry: country of the reporter, a two-letter code',
    occur_country LowCardinality(String) COMMENT 'occurcountry: country where the event happened, a two-letter code',
    serious Nullable(Bool) COMMENT 'At least one of the seriousness flags below applies',
    seriousness_death Nullable(Bool) COMMENT 'The event resulted in death. NULL in these flags is not stated',
    seriousness_life_threatening Nullable(Bool),
    seriousness_hospitalization Nullable(Bool),
    seriousness_disabling Nullable(Bool),
    seriousness_congenital_anomaly Nullable(Bool),
    seriousness_other Nullable(Bool),
    expedited LowCardinality(String) COMMENT 'fulfillexpeditecriteria: the report met the criteria for expedited (15-day) reporting. The source uses more codes than it documents, so the others stay as they are',
    company_number String COMMENT 'companynumb: identifier the reporting company gave the case',
    authority_number String COMMENT 'authoritynumb: identifier a regulatory authority gave the case',
    is_duplicate Bool COMMENT 'duplicate: the same case was also reported by other senders, listed in duplicates',
    duplicates Array(Tuple(source LowCardinality(String), number String)) COMMENT 'reportduplicate',
    reporter_country LowCardinality(String) COMMENT 'primarysource.reportercountry',
    reporter_qualification LowCardinality(String) COMMENT 'primarysource.qualification: Physician, Consumer or non-health professional, and so on',
    literature_reference String COMMENT 'primarysource.literaturereference: the article that described the case',
    sender LowCardinality(String) COMMENT 'sender.senderorganization: the company that sent the report',
    sender_type LowCardinality(String) COMMENT 'sender.sendertype',
    patient_age Nullable(Float64) COMMENT 'patient.patientonsetage: age at the event, in patient_age_unit',
    patient_age_unit LowCardinality(String) COMMENT 'patient.patientonsetageunit: Decade, Year, Month, Week, Day or Hour',
    patient_age_group LowCardinality(String) COMMENT 'patient.patientagegroup',
    patient_age_years Nullable(Float64) ALIAS patient_age * transform(patient_age_unit, ['Decade', 'Year', 'Month', 'Week', 'Day', 'Hour'], [10., 1., 1 / 12, 7 / 365.25, 1 / 365.25, 1 / 8766], NULL) COMMENT 'The age in years',
    patient_sex LowCardinality(String) COMMENT 'patient.patientsex: Male, Female or Unknown; empty if not given',
    patient_weight Nullable(Float64) COMMENT 'patient.patientweight, in kg',
    patient_death_date String COMMENT 'patient.patientdeath.patientdeathdate, YYYYMMDD, YYYYMM or YYYY',
    summary String COMMENT 'patient.summary.narrativeincludeclinical: mostly CASE EVENT DATE: and a date, not a narrative'
)
ENGINE = MergeTree
ORDER BY safety_report_id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
