-- The load ledger: one row per XML file taken from NCBI.
--
-- NCBI publishes PubMed as an annual baseline - a complete snapshot, 1,334 files of 30,000
-- citations each for 2026 - followed by a numbered daily update file for the rest of the year.
-- The numbering continues across the two, so `pubmed26n1335.xml.gz` is the first day after the
-- baseline ends at 1334, and a file is loaded exactly once whichever set it came from.
--
-- `citations` and `references` are what the parser emitted; `records_loaded` is what query_log
-- says reached the table, so the monitor has two counts of the same work to reconcile.
ATTACH TABLE datasets.pubmed_files UUID 'c88e6c4d-6f76-533a-b046-e2219b3bd972'
(
    file String,
    kind LowCardinality(String) COMMENT 'baseline or update',
    citations UInt32 COMMENT 'PubmedArticle records the parser read out of the file',
    deletions UInt32 COMMENT 'PMIDs the file withdrew, which only update files carry',
    references UInt32,
    records_loaded UInt32 COMMENT 'Rows query_log says the citation insert wrote',
    bytes UInt64 COMMENT 'Size of the gzipped file as NCBI served it',
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY file
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
