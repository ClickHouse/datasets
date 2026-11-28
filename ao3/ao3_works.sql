-- Every work on Archive of Our Own as of 2021-02-26, from the one-time data release AO3 made "for
-- fan statisticians": creation date, language, word count, whether it is complete, whether it is
-- restricted to logged-in users, and the ids of its tags. 7,269,693 works. No titles, authors,
-- text or work ids - AO3 did not release them.
--
-- work_number is the row's position in the released file, 1-based, added here so that rows can be
-- told apart; it is not an AO3 work id and cannot be turned into one.
ATTACH TABLE datasets.ao3_works UUID 'f4ab6367-af9e-5e8f-ab68-9317ae688254'
(
    work_number UInt32,
    creation_date Date,
    language LowCardinality(String) COMMENT 'AO3''s language code: en, zh, ru, es...',
    restricted Bool COMMENT 'Visible only to logged-in users',
    complete Bool,
    word_count Nullable(UInt32) COMMENT 'NULL for 2,268 works the file has no count for',
    tags Array(UInt32) COMMENT 'ids into ao3_tags: rating, warnings, category, fandoms, relationships, characters and freeform tags together'
)
ENGINE = MergeTree
ORDER BY (creation_date, work_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
