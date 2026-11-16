-- Everything said in the United Kingdom's parliaments, as Hansard recorded it: one row a
-- speech, from 1919 to last week.
--
-- From TheyWorkForYou's scrape of the official record, which is the only machine-readable
-- form of it. The underlying Hansard is Crown copyright under the Open Parliament Licence;
-- see the dataset README.
--
-- The XML is flat - headings and speeches are siblings - so `major_heading` and
-- `minor_heading` are carried forward from the last heading before the speech, which is how
-- a reader knows what is being debated. A speech with an empty `speaker_name` is the clerk
-- narrating the proceedings rather than a member talking.
ATTACH TABLE datasets.hansard_speeches UUID '4244e00f-334a-5d1c-be37-8bd4290efe3a'
(
    gid String COMMENT 'TheyWorkForYou global id, stable across scrapes: uk.org.publicwhip/debate/2015-05-27b.29.5',
    chamber LowCardinality(String) COMMENT 'commons, lords, westminster-hall, scotland, northern-ireland, and the written-answer and written-statement series of each',
    date Date32,
    scrape_version LowCardinality(String) COMMENT 'Hansard is revised; a, b, c are successive scrapes of the same day and only the last is loaded',
    seq UInt32 COMMENT 'Position of the speech within its day, from 1',
    speaker_name String COMMENT 'As Hansard printed it; empty where the clerk is narrating',
    person_id UInt32 COMMENT 'TheyWorkForYou person number, stable across a career and across name changes; 0 where unattributed',
    major_heading String COMMENT 'The order of business',
    minor_heading String COMMENT 'The item within it',
    time String COMMENT 'As recorded, which is not always a valid clock time',
    column String COMMENT 'The Hansard column number, for citing the printed record',
    text String CODEC(ZSTD(9)) COMMENT 'The speech, with inline markup removed',

    -- Full-text search over `text`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(text, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX text_text(text) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(text)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (chamber, date, seq)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
