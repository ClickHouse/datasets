-- What each snapshot held, page by page, and what could not be used: the accounting behind the two
-- other tables. One row per tracker, snapshot and kind of count.
ATTACH TABLE datasets.bittorrent_alluvion_pages UUID '0cca9b58-8086-5b6c-869a-2bc4449d762c'
(
    tracker LowCardinality(String),
    snapshot DateTime('UTC'),
    kind LowCardinality(String) COMMENT 'index / info_hash / peer_id: pages saved; listing_rows / session_rows: rows parsed; <page>_not_found, _db_error, _php_error, _truncated, _malformed: pages that held no usable data, and why',
    count UInt32
)
ENGINE = MergeTree
ORDER BY (tracker, snapshot, kind)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
