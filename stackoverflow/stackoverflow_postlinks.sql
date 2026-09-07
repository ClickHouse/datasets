ATTACH TABLE datasets.stackoverflow_postlinks UUID 'd3eb8fb4-26ae-5632-80c7-3e09712758e7'
(
    Id UInt64,
    CreationDate DateTime64(3, 'UTC'),
    PostId Int32,
    RelatedPostId Int32,
    LinkTypeId Enum8('Linked' = 1, 'Duplicate' = 3)
)
ENGINE = MergeTree
ORDER BY (PostId, RelatedPostId)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 86400;
