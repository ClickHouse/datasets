-- ATP ranking snapshots, one row per player per published list. The source keeps only the latest
-- file, so this table accumulates: every snapshot that has been seen since this dataset was first
-- loaded stays, which is what makes it a history rather than a photograph.
ATTACH TABLE datasets.tennis_rankings UUID '26b0471a-e165-55b2-bd35-a909da19ebbb'
(
    snapshot_date Date,                      -- the date in the file's name
    player_id String,
    rank UInt32,
    points UInt32
)
-- Replacing, because a snapshot seen twice should stay one row.
ENGINE = ReplacingMergeTree
ORDER BY (snapshot_date, player_id)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 3600;
