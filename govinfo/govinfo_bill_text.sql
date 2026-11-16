-- The full text of every version of every bill and resolution before the United States
-- Congress since 2013, as the Government Publishing Office printed it.
--
-- From govinfo's BILLS bulk data. Works of the US government; public domain.
--
-- One row a *version*, not a bill. A measure that moved is here several times over -
-- introduced, reported, engrossed, enrolled - and the differences between those rows are
-- what the legislative process did to it. Join `govinfo_bills` on (congress, bill_type,
-- number) for who sponsored it and what happened to it.
ATTACH TABLE datasets.govinfo_bill_text UUID 'aac69aba-758f-5ae5-89d2-7d76182a10bf'
(
    package_id String COMMENT 'The govinfo package: BILLS-119hr23ih. Resolves at govinfo.gov/app/details/<package_id>',
    congress UInt16,
    bill_type LowCardinality(String) COMMENT 'hr, s, hres, sres, hjres, sjres, hconres, sconres',
    number UInt32,
    version LowCardinality(String) COMMENT 'The GPO version code: ih introduced in House, es engrossed in Senate, enr enrolled, and about forty more',
    stage LowCardinality(String) COMMENT 'The same thing spelled out: Introduced-in-House, Enrolled-Bill',
    date Nullable(Date32) COMMENT 'The date of this version. Null for 5.7% of them - mostly engrossed texts, where the source leaves the element empty',
    title String COMMENT 'The Dublin Core title, which prefixes the citation: "119 HR 1000 IH: Providing..."',
    official_title String COMMENT 'The long title as printed, without the prefix',
    legis_num String COMMENT 'How the chamber numbers it: "H. R. 1000"',
    chamber String COMMENT 'IN THE HOUSE OF REPRESENTATIVES, or the Senate equivalent',
    text String COMMENT 'The measure itself, tags stripped and structure kept as line breaks',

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
ORDER BY (congress, bill_type, number, version)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
