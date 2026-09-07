-- Foursquare category taxonomy (6 levels).
ATTACH TABLE datasets.foursquare_categories UUID '16c7c94f-41e9-542d-a4a1-5b8f7f7962b4'
(
    category_id String,
    category_level UInt8,
    category_name String,
    category_label String,
    level1_category_id String,
    level1_category_name String,
    level2_category_id String,
    level2_category_name String,
    level3_category_id String,
    level3_category_name String,
    level4_category_id String,
    level4_category_name String,
    level5_category_id String,
    level5_category_name String,
    level6_category_id String,
    level6_category_name String
)
ENGINE = MergeTree
ORDER BY category_id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 21600;
