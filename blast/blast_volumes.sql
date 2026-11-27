-- The ledger: one row per BLAST database volume loaded into blast_sequences, with the entry count
-- blastdbcmd -info reports for it and the database's last-update stamp.
ATTACH TABLE datasets.blast_volumes UUID 'b7481a16-12cf-5bf7-a00e-d1aab0029eb5'
(
    db String,
    volume String,
    db_updated DateTime,
    sequences UInt64,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (db, volume)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
