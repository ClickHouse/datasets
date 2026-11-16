-- The catalogue of the United States National Archives: what is in the boxes, not the boxes.
--
-- Every archival description NARA publishes, from a whole record group down to a single
-- photograph - the agency that created it, the hierarchy it sits in, the dates it covers,
-- whether anyone may see it, and whether it has been digitised.
--
-- From NARA's own bulk bucket, read directly: works of the US government, public domain.
--
-- This is a finding aid, not the records. `digital_objects` counts the scans NARA has made
-- of an item and `na_id` resolves at https://catalog.archives.gov/id/<na_id>, which is
-- where the images are.
ATTACH TABLE datasets.nara_descriptions UUID '782882c6-c6b5-5b70-a96c-3d82a4923f60'
(
    na_id UInt64 COMMENT 'The National Archives Identifier; resolves at catalog.archives.gov/id/<na_id>',
    title String,
    level_of_description LowCardinality(String) COMMENT 'recordGroup, collection, series, fileUnit, item - the archival hierarchy from the top down',
    record_type LowCardinality(String),
    record_group UInt32 COMMENT 'The record group number, which is how American federal records are organised: 18 is the Army Air Forces',
    record_group_title String,
    series_title String COMMENT 'The series this sits in, where it sits in one',
    parent_na_id UInt64 COMMENT 'The immediate parent in the hierarchy',
    depth UInt16 COMMENT 'How many levels above this one there are',
    start_date Date32 COMMENT 'Inclusive start of the records described. 1900-01-01 is the zero value and means no date was given, not the year 1900',
    end_date Date32,
    coverage_start_date Date32 COMMENT 'What the records are about, where that differs from when they were made',
    coverage_end_date Date32,
    scope_and_content String COMMENT 'The archivist description of what is in it',
    arrangement String COMMENT 'How it is ordered on the shelf',
    local_identifier String COMMENT 'The identifier the creating agency used',
    creators Array(String) COMMENT 'The agencies and people who made the records',
    subjects Array(String),
    general_records_types Array(String) COMMENT 'Textual Records, Moving Images, Photographs and Other Graphic Materials, Sound Recordings, and so on',
    access_restriction LowCardinality(String) COMMENT 'Unrestricted, Restricted - Possibly, Restricted - Fully, Undetermined',
    use_restriction LowCardinality(String),
    digital_objects UInt32 COMMENT 'How many scans NARA holds for this description; 0 for the great majority',
    holding_unit String COMMENT 'Which archive building holds it',
    medium LowCardinality(String) COMMENT 'Paper, Film Reel, Photographic Print, and the rest',
    source_prefix LowCardinality(String) COMMENT 'The bucket prefix the row was read from: rg_18, coll_Wattenberg',

    -- Full-text search over `scope_and_content` and `title`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(scope_and_content, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX scope_and_content_text(scope_and_content) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(scope_and_content)) GRANULARITY 1,
    INDEX title_text(title) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(title)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (record_group, na_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
