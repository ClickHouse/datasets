-- VNDB's separate vote export, vndb-votes-latest.gz: one row per user per visual novel voted on,
-- 10 to 100. It is not a subset of vndb_ulist_vns.vote - the two disagree by about 100,000 votes
-- (2,067,981 here against 2,177,260 non-null votes there on 2026-11-28), and VNDB does not
-- document which votes each one leaves out. Both are published as they come.
--
-- The ids are written with VNDB's prefixes ('v17', 'u2') so that they join the other tables.
ATTACH TABLE datasets.vndb_votes UUID '637011aa-867f-5c3e-bd5f-1ca93ef6281b'
(
    vid String,
    uid String,
    vote UInt8,
    date Date32
)
ENGINE = MergeTree
ORDER BY (vid, uid)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
