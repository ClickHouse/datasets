ATTACH TABLE datasets.stackoverflow_posthistory UUID '43a48264-1647-5482-9025-b6b6f78ff916'
(
    Id UInt64,
    PostHistoryTypeId UInt8,
    PostId Int32,
    RevisionGUID String,
    CreationDate DateTime64(3, 'UTC'),
    UserId Int32,
    Text String,
    ContentLicense LowCardinality(String),
    Comment String,
    UserDisplayName String
)
ENGINE = MergeTree
ORDER BY (CreationDate, PostId)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 86400;
