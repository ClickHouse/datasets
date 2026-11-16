-- Every name anyone has used for a compound: brand names, codenames, CAS numbers, catalogue
-- numbers, systematic names, and a great deal of noise.
--
--     SELECT synonym FROM datasets.pubchem_synonyms WHERE cid = 2519   -- caffeine
--
-- This is the filtered list, which is PubChem's own cleanup of the unfiltered one - it drops
-- the depositor strings that are plainly not names. It is still not a controlled vocabulary:
-- the same string can name several CIDs, and a CAS number sits beside a trade name with nothing
-- to distinguish them but their shape.
--
-- Searching it is how a human finds a compound. `WHERE synonym = 'aspirin'` is the query; a
-- LIKE across two hundred million rows is not.
ATTACH TABLE datasets.pubchem_synonyms UUID '65caf796-c40c-5f87-9ea2-fd755eda2718'
(
    cid UInt32,
    synonym String,

    -- Full-text search over `synonym`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(synonym, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX synonym_text(synonym) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(synonym)) GRANULARITY 1
)
ENGINE = MergeTree
-- The synonym leads: this table exists to be looked up by name. Its own ORDER BY makes an
-- equality search on a name a binary search rather than a scan.
ORDER BY (synonym, cid)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
