-- The loader's ledger: one row a record group or collection prefix, written once its
-- descriptions are in. 367,000 JSONL objects is too many to re-read to find out what is
-- missing, so this is what a re-run resumes from.
ATTACH TABLE datasets.nara_prefixes UUID '30c3c3de-41a7-5d92-94cd-182ea0b5686e'
(
    prefix LowCardinality(String),
    descriptions UInt64,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY prefix
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
