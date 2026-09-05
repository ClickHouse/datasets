ATTACH TABLE datasets.stackoverflow_comments UUID '65cc3072-7ed6-5008-bca8-629dd6f4561e'
(
    Id UInt32,
    PostId UInt32,
    Score UInt16,
    Text String,
    CreationDate DateTime64(3, 'UTC'),
    UserId Int32,
    UserDisplayName LowCardinality(String)
)
ENGINE = MergeTree
PARTITION BY toYear(CreationDate)
ORDER BY CreationDate
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
