-- The full contents of each paper: the author's own source, as submitted.
--
-- This is LaTeX, not extracted prose. arXiv distributes what authors uploaded, and for the large
-- majority that is a TeX document plus its bibliography; converting it to plain text means
-- choosing a renderer and losing the maths, the structure and the citations. Storing the source
-- keeps all of it and leaves the choice to the reader. `format` says what actually arrived, since
-- a minority of submissions are PDF-only and some are withdrawn stubs.
--
-- The source comes from arXiv's S3 bucket, which is **requester-pays**: see the README for the
-- AWS credentials required and what the transfer costs. There is no free bulk route to full
-- text - arXiv asks explicitly that the corpus not be crawled off the website.
ATTACH TABLE datasets.arxiv_text UUID 'c6489c73-a61d-5f66-8160-3236546ff919'
(
    id String,
    version String,                        -- the version this source is for, e.g. 'v2'
    -- 'latex' when the submission is TeX source, 'pdf-only' when the author supplied only a PDF
    -- (there is no text to store, and `source` is empty), 'withdrawn' for withdrawal stubs.
    format LowCardinality(String),
    -- Every file in the submission, so a reader can tell a one-file paper from a project with
    -- figures, .bbl and style files.
    files Array(String),
    -- The concatenated text-bearing members of the submission. Binary members - figures, images -
    -- are listed in `files` but not stored: they are most of the bytes and none of the content.
    source String CODEC(ZSTD(6)),
    -- The true length of the submission's extracted source. Equal to length(source) for all
    -- but one paper in 3.2 million: 2412.11029 ships 3.33 GB of ancillary equation files, and
    -- ClickHouse will not accept a JSON object over 512 MiB, so `source` is clipped at 384 MiB
    -- and this keeps the real figure. Where the two differ, the text was cut.
    source_bytes UInt64,
    submission_bytes UInt64,               -- the whole submission including figures
    tarball String,                        -- which S3 tarball it came from
    retrieved_at DateTime DEFAULT now(),

    -- Full-text search over the submissions, case-insensitively.
    --
    -- The case folding is the index's own, not something done to the column: `preprocessor`
    -- is applied to each token as it is stored AND to the search term at query time, so the
    -- index holds lowercase tokens and `hasToken(source, 'ClickHouse')` finds them. Indexing
    -- `lowerUTF8(source)` instead would work too, but then every query has to repeat the wrapper
    -- and `ILIKE` stops matching the indexed expression.
    --
    -- `lowerUTF8` and not `lower`, which only maps A-Z: it would leave the index holding
    -- `zÜrich` and `ПРИВЕТ`, so a search in lower case would miss every word that was written
    -- in capitals and is not pure ASCII.
    --
    -- Which spelling you use decides whether the index is read at all. Measured with
    -- EXPLAIN indexes = 1:
    --
    --     hasToken(source, 'ClickHouse')        answered from the index, no granules read
    --     hasAllTokens / hasAnyTokens           likewise
    --     source ILIKE '%clickhouse%'           every granule
    --     source LIKE '%ClickHouse%'            every granule
    --     position(source, 'ClickHouse') > 0    every granule
    --     match(...), multiSearchAny(...)       every granule
    --
    -- Only the three has*Tokens functions read it. A substring search stays a scan, because an
    -- index of whole tokens cannot say which token a fragment might be inside. For a phrase,
    -- narrow with hasAllTokens and recheck adjacency with position().
    -- See queries/05_full_text_search.sql.
    --
    -- The tokenizer splits on anything that is not a letter or a digit, and it is UTF-8 aware:
    -- `Zürich` and `Привет` are single tokens. Chinese and Japanese are not, having no spaces
    -- to split on - a run of them becomes one token, and word search there needs `ngrams`.
    --
    -- It cannot change an answer, only the work done to reach one.
    --
    -- GRANULARITY is written here for the form and then ignored: a text index covers a whole
    -- part in one segment, so whatever number you declare, SHOW CREATE TABLE reads back
    -- GRANULARITY 100000000. Declaring 1 and declaring 4 produce the same index.
    INDEX source_text(source) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(source)) GRANULARITY 1
)
ENGINE = ReplacingMergeTree(retrieved_at)
ORDER BY (id, version)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
