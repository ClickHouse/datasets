-- The reference lists of the works above, one row per citation, in the order the publisher deposited
-- them. `ref_doi` is filled only where the publisher identified the cited work by DOI, which is what
-- makes this a citation graph; the rest is free text and is all a reader gets for older references.
ATTACH TABLE datasets.crossref_references UUID '2dc036e1-5907-5e21-816f-ec0998c93683'
(
    doi String,                                 -- the citing work
    sequence UInt16,                            -- position in its reference list, from 1
    ref_doi String,                             -- the cited work, '' when not deposited as a DOI
    key String,                                 -- the publisher's own label for this reference
    unstructured String,                        -- the whole citation as one string
    article_title String,
    journal_title String,
    volume String,
    first_page String,
    year UInt16,
    author String,

    -- Full-text search over `article_title`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(article_title, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX article_title_text(article_title) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(article_title)) GRANULARITY 1
)
ENGINE = ReplacingMergeTree
ORDER BY (doi, sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
