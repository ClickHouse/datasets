-- Parent link of every Hacker News item (id -> parent, 0 for stories), the source of the hackernews_parents dictionary.
-- Kept as a separate compact table so that the dictionary does not depend on the wide hackernews table
-- (whose root_id default depends on the dictionary).
ATTACH TABLE datasets.hackernews_parent_links UUID 'bc26b678-83c0-5572-892b-c95dfba40647'
(
    update_time DateTime DEFAULT now(),
    id UInt32,
    parent UInt32
)
ENGINE = ReplacingMergeTree(update_time)
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
