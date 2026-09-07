ATTACH TABLE datasets.stackoverflow_votes UUID '0175b1d0-9929-581b-8c3e-cc3d68ee5a97'
(
    Id UInt32,
    PostId Int32,
    VoteTypeId UInt8,
    CreationDate DateTime64(3, 'UTC'),
    UserId Int32,
    BountyAmount UInt8
)
ENGINE = MergeTree
ORDER BY (VoteTypeId, CreationDate, PostId, UserId)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 86400;
