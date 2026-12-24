-- openFDA drug/event: the drugs of each FAERS report, suspects and everything else the patient took.
ATTACH TABLE datasets.openfda_drug_event_drugs UUID '15007b57-09c3-50d6-a414-144f5d390545'
(
    safety_report_id String,
    receive_date Nullable(Date32) COMMENT 'Of the report, as in openfda_drug_events',
    n UInt16 COMMENT 'Position of the drug in the report, from 1',
    role LowCardinality(String) COMMENT 'drugcharacterization: Suspect, Concomitant or Interacting',
    medicinal_product String COMMENT 'medicinalproduct: the drug as reported: a brand, a substance, or a misspelling of one',
    active_substance String COMMENT 'activesubstance.activesubstancename; several are separated with a backslash',
    openfda_id UInt64 COMMENT 'The harmonized product data that FDA matched to this name: id in openfda_drug_products. 0 is no match',
    indication LowCardinality(String) COMMENT 'drugindication: what the drug was taken for, a MedDRA term',
    dosage_text String COMMENT 'drugdosagetext: the dose as reported',
    dose Nullable(Float64) COMMENT 'drugstructuredosagenumb',
    dose_unit LowCardinality(String) COMMENT 'drugstructuredosageunit',
    doses_per_interval Nullable(Float64) COMMENT 'drugseparatedosagenumb: how many doses in each interval',
    dose_interval Nullable(Float64) COMMENT 'drugintervaldosageunitnumb: length of the interval, in dose_interval_unit',
    dose_interval_unit LowCardinality(String) COMMENT 'drugintervaldosagedefinition',
    cumulative_dose Nullable(Float64) COMMENT 'drugcumulativedosagenumb: total taken until the first reaction',
    cumulative_dose_unit LowCardinality(String) COMMENT 'drugcumulativedosageunit',
    dosage_form LowCardinality(String) COMMENT 'drugdosageform, as reported',
    route LowCardinality(String) COMMENT 'drugadministrationroute',
    start_date String COMMENT 'drugstartdate: YYYYMMDD, YYYYMM or YYYY, as precise as it was reported',
    end_date String COMMENT 'drugenddate, likewise',
    treatment_duration Nullable(Float64) COMMENT 'drugtreatmentduration',
    treatment_duration_unit LowCardinality(String) COMMENT 'drugtreatmentdurationunit',
    action_taken LowCardinality(String) COMMENT 'actiondrug: whether the drug was withdrawn, or its dose changed',
    dechallenge LowCardinality(String) COMMENT 'drugadditional: did the reaction go away when the drug was stopped',
    rechallenge LowCardinality(String) COMMENT 'drugrecurreadministration: did it come back when the drug was given again',
    recurrences Array(Tuple(meddra_version LowCardinality(String), reaction LowCardinality(String))) COMMENT 'drugrecurrence: the reactions that came back',
    authorization_number LowCardinality(String) COMMENT 'drugauthorizationnumb: the application number, mostly NDA, ANDA or BLA without the prefix',
    batch_number String COMMENT 'drugbatchnumb'
)
ENGINE = MergeTree
ORDER BY (medicinal_product, safety_report_id, n)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
