-- What each namespace is called, per wiki.
--
-- The numbers are the same on every wiki and the names are not: namespace 14 is `Category`
-- on the English Wikipedia, `Categoria` on the Corsican, `Kategorie` on the German. Taken
-- from the <siteinfo> block at the head of each dump, which is the authoritative list for
-- that wiki at that moment.
ATTACH TABLE datasets.wikipedia_namespaces UUID 'd75e3952-fcc4-5590-b3d8-a64c2eacd431'
(
    wiki LowCardinality(String),
    lang LowCardinality(String),
    dump_date Date,
    namespace Int32,
    name String COMMENT 'Empty for namespace 0, which has no prefix'
)
ENGINE = ReplacingMergeTree(dump_date)
ORDER BY (wiki, namespace)
SETTINGS disk = 'wikipedia', refresh_parts_interval = 86400;
