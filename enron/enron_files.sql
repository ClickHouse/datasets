-- The load ledger: one row for the archive, since the corpus is a single frozen file.
--
-- CMU has published the same tarball since 2015 and the corpus has not changed; there is one
-- unit of work and this records what it contained. `source_files` is the number of message files
-- counted in the archive and `rows_loaded` is what query_log says arrived, so the monitor has
-- two independent numbers for the same load - a parser that silently skipped a tenth of the
-- mailboxes is the failure that would otherwise look exactly like a smaller corpus.
ATTACH TABLE datasets.enron_files UUID '3ce32fd3-0de7-59f5-94ed-ff1aa8d5e4a7'
(
    archive String,                             -- the tarball name, which carries its date
    bytes UInt64,
    source_files UInt64,                        -- message files in the archive
    rows_loaded UInt64,
    parse_failures UInt64,                      -- files the email parser could not read at all
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
-- No PARTITION BY. One row.
ORDER BY archive
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
