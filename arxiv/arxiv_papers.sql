-- Every paper on arXiv: metadata and abstract, from 1991 to today.
--
-- Harvested through OAI-PMH, which is free, complete and the route arXiv asks people to use.
-- The full text of each paper is in arxiv_text, which comes from somewhere else entirely - see
-- that table and the README.
--
-- One row per paper, not per version. A paper's revision history is in `versions`, because a v7
-- is the same paper as its v1 and collapsing them would make "how many papers are there" a
-- question about submissions instead.
ATTACH TABLE datasets.arxiv_papers UUID 'e1038682-a272-5120-b55a-aed4e02f96e3'
(
    -- Two id schemes coexist and both are permanent: the pre-2007 'hep-th/9901001' with an
    -- archive prefix, and the modern '2301.12345'. Kept as arXiv writes them.
    id String,
    title String,
    abstract String,
    -- A single string as arXiv publishes it, comma separated and in submission order. It is not
    -- reliably splittable - names contain commas, collaborations are single authors - so it is
    -- kept whole rather than guessed into an array.
    authors String,
    submitter String,
    -- Every category the paper is filed under; the first is the primary one.
    categories Array(LowCardinality(String)),
    primary_category LowCardinality(String),
    comments String,                       -- the author's note: page count, figures, conference
    journal_ref String,                    -- where it was published, if it was
    doi String,
    report_no String,
    license String,                        -- a URL, or empty for the older default terms
    acm_class String,
    msc_class String,
    -- One entry per revision, oldest first. `size` is arXiv's own human string ("622kb").
    versions Nested(version String, date DateTime, size String),
    created Date,                          -- date of v1
    updated Date,                          -- date of the latest version
    datestamp Date,                        -- when the OAI record last changed
    retrieved_at DateTime DEFAULT now(),

    -- Full-text search over `abstract`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(abstract, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX abstract_text(abstract) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(abstract)) GRANULARITY 1
)
ENGINE = ReplacingMergeTree(retrieved_at)
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
