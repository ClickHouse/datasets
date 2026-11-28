-- The cover images Open Library holds: their pixel size and the day each was added. The id is the
-- one in the `covers` arrays of editions and works, and the image itself is at
-- https://covers.openlibrary.org/b/id/<id>-L.jpg (S, M and L sizes). The images are not in this
-- table.
ATTACH TABLE datasets.openlibrary_covers UUID 'ba5ecb81-e735-5361-9f79-fd4714a16294'
(
    id UInt64,
    width UInt32,
    height UInt32,
    date Date COMMENT 'When the cover was added; 2007-12-31 for those already there when this was first recorded'
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
