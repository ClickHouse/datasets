-- Every law the United States Congress has enacted since 1789, in full, as printed.
--
-- From two govinfo collections that publish the same USLM element. STATUTE is the Statutes
-- at Large, 138 bound volumes from the First Congress onward; PLAW is the slip laws of the
-- congresses whose volume has not been printed yet. Works of the US government; public
-- domain. The `source` column says which one a row came from, and the overlap between them
-- is dropped at load in favour of STATUTE, which is the authoritative printed text.
--
-- The vocabulary changes with the centuries and the schema does not: an 1789 law is a
-- `Chapter` numbered in Roman numerals, a modern one is a `Public Law` numbered in Arabic,
-- so `number` is a string. What is stable throughout is the Statutes at Large citation -
-- volume and page - which is why that is the sort key.
ATTACH TABLE datasets.govinfo_statutes UUID 'd7ce019c-1b5f-576e-8bed-76420c6c674a'
(
    volume UInt16 COMMENT 'The Statutes at Large volume: 1 is 1789-1799, 138 is 2024',
    page UInt32 COMMENT 'The page the law starts on. Pagination runs through a volume, so (volume, page) orders history',
    congress UInt16,
    session UInt8 COMMENT '1 or 2, where the source records it; 0 where it does not',
    law_type LowCardinality(String) COMMENT 'Public Law, Private Law, Chapter, Resolution - the term of the era',
    number String COMMENT 'Roman in the early volumes, Arabic from the 20th century',
    citation String COMMENT 'The readable form: "Public Law 118-35", "Chapter I"',
    stat_citation String COMMENT 'The canonical form: "138 Stat. 3"',
    approved_date Nullable(Date32) COMMENT 'When it was signed',
    title String,
    public_private LowCardinality(String),
    source LowCardinality(String) COMMENT 'STATUTE or PLAW',
    text String COMMENT 'The law as printed. Early volumes carry the marginal notes of the original page inline, because that is where the digitisation put them',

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
ORDER BY (volume, page)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
