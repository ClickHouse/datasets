-- Every tag on Archive of Our Own as of 2021-02-26, from the same one-time release as ao3_works:
-- 14,467,138 tags, with their type, whether they are canonical, how often they are used, and the
-- canonical tag they were merged into.
--
-- AO3 withheld the name of any tag used fewer than five times: 12,845,163 of them read 'Redacted'.
-- Their id, type and merger are still there, so a redacted synonym still leads to its canonical
-- tag through merger_id.
ATTACH TABLE datasets.ao3_tags UUID '7c019eae-9d08-5f52-ae9a-7cb90befe056'
(
    id UInt32,
    type LowCardinality(String) COMMENT 'Rating, ArchiveWarning, Category, Fandom, Relationship, Character, Freeform, Media or UnsortedTag',
    name String COMMENT '''Redacted'' for tags with fewer than five uses',
    canonical Bool COMMENT 'A canonical tag is the one that synonyms are merged into and filters use',
    cached_count UInt32 COMMENT 'AO3''s approximate count of uses at the time of the release',
    merger_id Nullable(UInt32) COMMENT 'The canonical tag this one is a synonym of'
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
