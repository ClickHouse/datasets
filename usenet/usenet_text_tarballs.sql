-- The load ledger for usenet_text_articles: one row per tarball successfully loaded.
--
-- This is what makes a 0.98 TB load restartable. The loader asks this table what it has
-- already done and downloads nothing else; a tarball is written here only after its articles
-- have been moved into usenet_text_articles, so an interrupted run leaves a staging table to
-- drop and nothing half-loaded to find.
ATTACH TABLE datasets.usenet_text_tarballs UUID 'fc5f06ee-a530-41fa-ac34-4b3ba95efb05'
(
    item LowCardinality(String),        -- the Internet Archive item: 'textusenet-backup_r'
    tarball String,                     -- 'rec.tar.gz'
    hierarchy LowCardinality(String),   -- 'rec'
    download_bytes UInt64,              -- the tarball's size as the Archive serves it
    articles UInt64,                    -- rows added to usenet_text_articles from it
    undated UInt32,                     -- of those, how many had no readable Date header
    loaded_at DateTime
)
ENGINE = MergeTree
ORDER BY (item, tarball)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
