ATTACH TABLE datasets.stackoverflow_users UUID '38297357-3f22-5e30-996f-156868f6cfac'
(
    Id Int32,
    Reputation Int32,
    CreationDate DateTime64(3, 'UTC') CODEC(Delta(8), ZSTD(1)),
    DisplayName String,
    LastAccessDate DateTime64(3, 'UTC'),
    AboutMe String,
    Views UInt32,
    UpVotes UInt32,
    DownVotes UInt32,
    WebsiteUrl String,
    Location LowCardinality(String),
    AccountId Int32
)
ENGINE = MergeTree
ORDER BY (Id, CreationDate)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 86400;
