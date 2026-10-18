-- The load ledger: one row per directory of the export's supporting-file tree.
--
-- The b-files are crawled rather than downloaded: 218,086 files and 29 GB from oeis.org, which
-- is a volunteer-funded server. The unit of work is one directory of a thousand A-numbers -
-- about 600 b-files and 140 MB - and the loader does a few of them per run, so a full crawl
-- takes days by design rather than by accident.
--
-- `files` is what the directory held and `terms` what came out of them, both counted by the
-- parser; `terms_loaded` comes from query_log. Two independent counts of the same insert.
ATTACH TABLE datasets.oeis_bfiles_loaded UUID '046fbab6-ed5e-54ce-b18e-d330849cbc5d'
(
    prefix LowCardinality(String),              -- 'A000', 'A001', … the export's directory name
    files UInt32,                               -- b-files in that directory
    terms UInt64,                               -- from the parser
    terms_loaded UInt64,                        -- from query_log
    too_big_for_int256 UInt64,
    bytes UInt64,                               -- downloaded
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY prefix
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
