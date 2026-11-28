-- One row per granted patent since 1976.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_patent UUID 'cce7bb4d-38a6-59b5-8fb9-d8d05c4719d9'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    patent_type LowCardinality(String) COMMENT 'utility, design, plant, reissue, defensive publication, statutory invention registration',
    patent_date Nullable(Date32) COMMENT 'Grant date',
    patent_title String,
    wipo_kind LowCardinality(String) COMMENT 'WIPO ST.16 kind code: B1, B2, S1, P2, E ...',
    num_claims Nullable(UInt32),
    withdrawn Nullable(Bool) COMMENT 'The patent was withdrawn before issue; its number was never used for another patent',
    filename LowCardinality(String) COMMENT 'The weekly USPTO XML/APS file the record was parsed from'
)
ENGINE = MergeTree
ORDER BY patent_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'One row per granted patent since 1976. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
