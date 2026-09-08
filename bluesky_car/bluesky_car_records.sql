-- Every record held in the AT Protocol repositories we mirrored: posts, likes, follows, blocks,
-- lists, profiles, starter packs - whatever the account has. Reconstructed from repository CAR files
-- rather than from the firehose, so this is the *surviving state* of each repo at the moment it was
-- fetched: it reaches back to the account's first post, and it contains nothing that has been deleted.
ATTACH TABLE datasets.bluesky_car_records UUID '7a1e192f-1252-5355-a659-9f629d226889'
(
    did String,                              -- the repository this record lives in
    collection LowCardinality(String),       -- 'app.bsky.feed.post', 'app.bsky.graph.follow', ...
    rkey String,                             -- record key; at://<did>/<collection>/<rkey> addresses it
    cid String,                              -- content hash of the record itself
    created_at Nullable(DateTime64(3)),      -- record.createdAt, which the author's clock decides
    record JSON                              -- the record as deposited
)
-- ReplacingMergeTree because the mirror is built over days in resumable chunks: a repository fetched
-- twice - after an interruption, or on a later pass to refresh it - replaces its records rather than
-- doubling them. (did, collection, rkey) is the record's identity; at://<did>/<collection>/<rkey>.
ENGINE = ReplacingMergeTree
ORDER BY (collection, did, rkey)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
