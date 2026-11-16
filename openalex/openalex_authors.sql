-- 101 million disambiguated authors.
--
-- Disambiguation is the point. The same person publishes as "J. Smith", "John Smith" and
-- "Smith, J.A." across thirty years and four institutions, and OpenAlex resolves that into one
-- id - imperfectly, which is why `display_name_alternatives` and the ORCID are both kept. An
-- ORCID is self-asserted and authoritative; an OpenAlex author id is inferred and is not.
ATTACH TABLE datasets.openalex_authors UUID 'fd764b6b-619b-5d5b-b482-b9c9fb69e7a1'
(
    id UInt64,                                  -- A-number
    display_name String,
    display_name_alternatives Array(String),    -- the name variants folded into this id
    orcid String,                               -- bare ORCID, '' where there is none
    works_count UInt32,
    cited_by_count UInt32,
    h_index UInt32,
    i10_index UInt32,
    mean_citedness Float32,                     -- summary_stats 2-year mean citedness
    last_known_institution_ids Array(UInt64),
    updated_date Date,
    INDEX orcid_bf orcid TYPE bloom_filter(0.01) GRANULARITY 4,

    -- Full-text search over `display_name`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(display_name, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX display_name_text(display_name) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(display_name)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
