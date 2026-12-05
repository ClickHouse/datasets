-- The 37 daily trace files and how much of each survives. The traces are known only from the
-- Internet Archive's crawl of June 2007, which kept the first 100 MiB of every file, so all but
-- the last day end hours early: `complete` says whether the archived copy is the whole file.
ATTACH TABLE datasets.gnutella_traces UUID '2e606bc3-15da-5a11-8a4d-706927d02fc9'
(
    trace Date COMMENT 'the day the file starts, from its name',
    file String COMMENT 'the original file name',
    capture String COMMENT 'Wayback Machine capture timestamp',
    original_bytes UInt64 COMMENT 'gzip size of the file as the authors published it',
    archived_bytes UInt64 COMMENT 'gzip size of what the archive kept',
    complete Bool,
    lines UInt32 COMMENT 'complete lines in the archived copy (a cut file ends in a partial line, which is dropped)',
    first_event DateTime('UTC'),
    last_event DateTime('UTC')
)
ENGINE = MergeTree
ORDER BY trace
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
