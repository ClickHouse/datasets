-- People credited in the cast or crew of any show: one row per person.
--
-- Collected from the person objects embedded in tvmaze_cast and tvmaze_crew credits; when the
-- same person appears under several shows, the copy with the newest `updated` wins. A person
-- with no show-level credit (only guest roles, say) is not here: TVmaze's /people index would
-- add them at the price of a second crawl, and without credits they would be names only.
--
-- These are TVmaze's public profiles - actors, presenters, writers, producers - with the
-- birthday, death date and gender TVmaze shows on its site.
ATTACH TABLE datasets.tvmaze_people UUID '2166dffa-a976-5497-95f8-cc81fc2fd6d3'
(
    id UInt32 COMMENT 'TVmaze person id: https://www.tvmaze.com/people/<id>',
    url String,
    name String,
    country_code LowCardinality(String) COMMENT 'Country of birth, ISO 3166-1 alpha-2; empty when not known',
    birthday Nullable(Date32),
    deathday Nullable(Date32),
    gender LowCardinality(String) COMMENT 'Male, Female, or empty when not known',
    image_medium String,
    image_original String,
    cast_credits UInt32 COMMENT 'Rows in tvmaze_cast',
    crew_credits UInt32 COMMENT 'Rows in tvmaze_crew',
    updated DateTime('UTC')
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
