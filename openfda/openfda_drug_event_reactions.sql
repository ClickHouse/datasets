-- openFDA drug/event: the reactions of each FAERS report, as MedDRA preferred terms.
ATTACH TABLE datasets.openfda_drug_event_reactions UUID '0516b9e1-a953-56d4-856f-62b7e9608176'
(
    safety_report_id String,
    receive_date Nullable(Date32) COMMENT 'Of the report, as in openfda_drug_events',
    n UInt16 COMMENT 'Position of the reaction in the report, from 1',
    reaction LowCardinality(String) COMMENT 'reactionmeddrapt: MedDRA preferred term, in British spelling',
    meddra_version LowCardinality(String) COMMENT 'reactionmeddraversionpt',
    outcome LowCardinality(String) COMMENT 'reactionoutcome: how the reaction ended at the time of the report'
)
ENGINE = MergeTree
ORDER BY (reaction, safety_report_id, n)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
