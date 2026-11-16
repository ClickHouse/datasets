-- Abstracts, as OpenAlex stores them: an inverted index rather than running text.
--
-- About 390 million works have one, and this column alone is 36% of the bytes in the snapshot -
-- measured, reading `id` and `abstract_inverted_index` from a 1,020 MiB works file moves 362 MiB
-- where `id` alone moves 7 MiB. That is why it is a table of its own: nothing that does not want
-- an abstract should pay for one.
--
-- The inverted index is a JSON object mapping each word to the positions it occupies:
-- {"Despite":[0],"growing":[1],"interest":[2,45], …}. OpenAlex publishes it in this form for
-- copyright reasons - the word positions are facts about the text rather than the text - and
-- reconstructing the abstract is a sort by position:
--
--     SELECT arrayStringConcat(arrayMap(x -> x.1, arraySort(x -> x.2, arrayFlatten(arrayMap(
--         kv -> arrayMap(p -> (kv.1, p), kv.2),
--         JSONExtractKeysAndValues(inverted_index, 'Array(UInt32)'))))), ' ') AS abstract
--     FROM datasets.openalex_abstracts WHERE work_id = 2741809807
--
-- queries/05_abstract_text.sql has that as a runnable query. It is stored as the source publishes
-- it rather than reconstructed on load, because the reconstruction is lossy about whitespace and
-- because a reader who wants term positions - which is most of what an inverted index is for -
-- would have to rebuild them.
ATTACH TABLE datasets.openalex_abstracts UUID '3be66c64-40f3-575b-be54-efeee35ba78b'
(
    work_id UInt64,
    inverted_index String,                      -- JSON: word -> array of positions

    -- Full-text search over `inverted_index`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(inverted_index, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX inverted_index_text(inverted_index) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(inverted_index)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY work_id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
