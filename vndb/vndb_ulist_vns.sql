-- Users' visual novel lists: when added, started and finished, the vote (10-100) and labels.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_ulist_vns UUID 'dec42ed9-e2bd-5a01-afe5-f422f5eda913'
(
    `uid` String,
    `vid` String,
    `added` Date32,
    `lastmod` Date32,
    `vote_date` Nullable(Date32),
    `started` Nullable(Date32),
    `finished` Nullable(Date32),
    `vote` Nullable(Int16),
    `notes` String,
    `labels` Array(Int16)
)
ENGINE = MergeTree
ORDER BY (uid, vid)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
