-- Full text of every claim of every granted patent, one row per claim. From one file per grant year.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_claims UUID 'c61dd40b-8239-5325-8d2c-cf46f6032bc9'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    claim_sequence UInt32,
    claim_text String,
    dependent String COMMENT 'The claims this one depends on, as written: "claim 1", "claim 1 or 2"; empty for an independent claim',
    claim_number String COMMENT '0-padded claim number; a range when claims were cancelled',
    exemplary Nullable(Bool) COMMENT 'The exemplary claim printed in the Official Gazette',
    file_year UInt16 COMMENT 'The year in the name of the source file this row came from'
)
ENGINE = MergeTree
ORDER BY (patent_id, claim_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Full text of every claim of every granted patent, one row per claim. From one file per grant year. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
