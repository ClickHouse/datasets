-- Users' votes on which image to show for a visual novel.
--
-- From VNDB's nightly database export, replaced whole on every load. The columns and types are
-- derived from the export's own schema by vndb/convert.py; see vndb/README.md.
ATTACH TABLE datasets.vndb_vn_image_votes UUID '3e7bcc9f-026f-5cb8-bdf7-32961b9edf2f'
(
    `vid` String,
    `uid` String,
    `img` String
)
ENGINE = MergeTree
ORDER BY (vid, uid, img)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
