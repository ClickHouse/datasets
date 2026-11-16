-- The 124 million things Wikidata knows about: one row an entity, with its English label and
-- description and the size of everything else it has.
--
-- An entity is an item (`Q42`, Douglas Adams) or a property (`P31`, "instance of"). Items are
-- almost all of it; the ~12,000 properties are the vocabulary every statement is written in, and
-- they are in this same table, told apart by `type`. Lexemes - Wikidata's dictionary, `L1` and
-- its forms and senses - are a separate dump and are not loaded.
--
-- `label` and `description` are the English ones, copied in from `wikidata_terms` because almost
-- every query wants them and the join is over two billion rows. They are empty where English has
-- none - about a third of items, which is the usual shape of a project with 400 languages and no
-- obligation to use any particular one. The other languages are in `wikidata_terms`.
--
-- The counts say how much is in the other tables without reading them: `statements` is the number
-- of rows this entity has in `wikidata_claims`, `labels` + `descriptions` + `aliases` the number
-- in `wikidata_terms`, `sitelinks` the number in `wikidata_sitelinks`. An item with one statement
-- and no sitelinks is a stub somebody imported; an item with four hundred is a country.
--
-- `modified` is when the entity last changed, and it moves for mechanical reasons as often as
-- editorial ones - a bot adding an identifier touches a million items in a week.
ATTACH TABLE datasets.wikidata_entities UUID 'ad172643-9845-507b-94d6-dc7595a6dbfe'
(
    id String COMMENT 'Q42, P31, L1 - the identifier everything else joins on',
    type LowCardinality(String) COMMENT 'item or property; the lexeme dump is not loaded',
    datatype LowCardinality(String) COMMENT 'Properties only: what kind of value this property takes',
    label String COMMENT 'The English label, empty where there is none',
    description String COMMENT 'The English description',
    labels UInt16 COMMENT 'Labels in all languages',
    descriptions UInt16,
    aliases UInt16,
    statements UInt32 COMMENT 'Rows this entity has in wikidata_claims',
    sitelinks UInt16 COMMENT 'Rows in wikidata_sitelinks - the wikis with a page about it',
    lastrevid UInt64 COMMENT 'The Wikidata revision this row is from',
    modified DateTime('UTC') COMMENT 'When the entity last changed, for any reason including a bot run',

    -- Full-text search over `label` and `description`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(label, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX label_text(label) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(label)) GRANULARITY 1,
    INDEX description_text(description) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(description)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
