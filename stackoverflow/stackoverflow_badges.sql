ATTACH TABLE datasets.stackoverflow_badges UUID '6f745d12-13a4-5c90-8998-6d72c72af066'
(
    Id UInt32,
    UserId Int32,
    Name LowCardinality(String),
    Date DateTime64(3, 'UTC'),
    Class Enum8('Gold' = 1, 'Silver' = 2, 'Bronze' = 3),
    TagBased Bool
)
ENGINE = MergeTree
ORDER BY UserId
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 86400;
