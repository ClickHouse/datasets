-- The named entities spaCy found in each post: about 257 million mentions of people, places,
-- organisations, dates and the rest.
--
-- This is the other half of what the paper added to the raw 4chan API output, and it is what
-- makes the corpus tractable without reading it: who and what /pol/ talked about, when, and how
-- toxic the posts mentioning them were.
--
-- The labels are spaCy's standard OntoNotes set. The ones that matter here:
--
--   PERSON   people, including fictional     NORP     nationalities, religious or political groups
--   ORG      companies, institutions         GPE      countries, cities, states
--   LOC      non-GPE locations               EVENT    named hurricanes, wars, sporting events
--   DATE     absolute or relative dates      FAC      buildings, airports, highways
--   WORK_OF_ART  titles of works             LAW      named legal documents
--
-- `NORP` is the label to know on this board: it is where the ethnic and religious terms land,
-- and it is a third of the non-date entities.
--
-- spaCy was trained on edited English and /pol/ is neither, so the recall is poor and the
-- precision is worse on slang, deliberate misspellings and the board's coded vocabulary. An
-- entity count here is a lower bound on mentions, not a measurement of them.
--
-- `start` and `end` are character offsets into the post's `com` **as the model saw it**, which
-- is after HTML entity decoding; they will not line up with `substring(com, ...)`.
ATTACH TABLE datasets.fourchan_pol_entities UUID '55cd16d5-b222-5825-946f-6557805aca70'
(
    label LowCardinality(String) COMMENT 'PERSON, NORP, ORG, GPE, DATE, CARDINAL, ...',
    text String COMMENT 'The span spaCy matched, verbatim',
    no UInt64 COMMENT 'The post it was found in - joins to fourchan_pol_posts.no',
    thread UInt64,
    time DateTime('UTC') COMMENT 'The time of that post, denormalised so a time series needs no join',
    start UInt32 COMMENT 'Character offset into the decoded comment, not into `com`',
    end UInt32,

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
ORDER BY (label, text, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
