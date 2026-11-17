-- TinyStories, the variant that kept the instructions.
--
-- Short stories written by GPT-3.5 and GPT-4 under a constraint: use only words a typical three-
-- to four-year-old understands. Eldan and Li generated them to ask how small a language model can
-- be and still write coherent English (arXiv:2305.07759). Their answer: trained on this, models
-- below 10 million parameters - or with a single transformer block - produce fluent, consistent
-- multi-paragraph stories with almost perfect grammar, where GPT-2 small at 125 M parameters
-- trained on web text can rarely manage a coherent sentence.
--
-- This table comes from `TinyStories_all_data.tar.gz` rather than from the plain text or the
-- Parquet, because that is the only form that keeps the *prompt*. Every story was asked for with
-- three random words it had to contain and a set of narrative features it had to show, and both
-- are here. That makes the corpus queryable in a way a pile of stories is not: the words and
-- features are the independent variable of the experiment, and `story` is the result.
--
-- `id` is ours, not the source's: the records carry no identifier, so it is a counter assigned in
-- shard-name order as the archive is read. It is stable across reloads because the shards are
-- read sorted, and `shard` says which file a story came from.
ATTACH TABLE datasets.tinystories UUID '2e6f187c-b1ee-5484-8be3-4336ce8d627c'
(
    id UInt32 COMMENT 'Assigned by this loader in shard order; the source has no identifier',
    shard LowCardinality(String) COMMENT 'The file inside the archive, e.g. data42.json',
    story String,
    summary String COMMENT 'One sentence, written by the same model that wrote the story',
    source LowCardinality(String) COMMENT 'Which model wrote it: GPT-4 or GPT-3.5',
    words Array(String) COMMENT 'The words the story was required to use - typically a verb, a noun and an adjective',
    features Array(String) COMMENT 'The narrative features it was required to show: Dialogue, Twist, MoralValue, BadEnding, Foreshadowing, Conflict',
    prompt String COMMENT 'The generation prompt in full. Read out of the JSON key "prompt:", trailing colon and all - that is how the source spells it',

    -- Full-text search over `story` and `summary`, case-insensitively. The `preprocessor` folds
    -- each token as it is stored and folds the search term the same way at query time, so the
    -- column itself is untouched and `hasToken(story, 'Word')` matches whatever case was used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX story_text(story) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(story)) GRANULARITY 1,
    INDEX summary_text(summary) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(summary)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
