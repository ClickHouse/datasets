-- The multilingual captions people have written for Commons files: about 11 million of them,
-- over 150 million files.
--
-- A caption is the one-line "what is this" that the upload form asks for, stored as the label
-- of the file's mediainfo entity. It is not the file description page, which is wikitext and
-- is not in this dataset, and it is not the file name.
--
-- The coverage is the story: fewer than one file in ten has a caption in any language at all.
-- Structured data arrived on Commons in 2019 and the backlog is fifteen years deep.
ATTACH TABLE datasets.commons_captions UUID '9578bdfb-14b2-56d1-9559-2ebdb3b0eced'
(
    page_id UInt64,
    language LowCardinality(String),
    caption String
)
ENGINE = MergeTree
ORDER BY (page_id, language)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
