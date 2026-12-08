-- Fifty billion log lines indexed for phrase search: the SearchBench table.
--
-- SearchBench (https://github.com/serenedb/searchbench, Apache-2.0, SereneDB) is a benchmark of
-- full-text search engines on log-shaped data - ClickHouse, Elasticsearch, OpenSearch, CrateDB,
-- ArangoDB and others, 92 queries each. It reads the same corpus as TextBench: one day of
-- synthetic OpenTelemetry output, 2025-09-23, from the OpenTelemetry demo shop. That corpus is
-- also in this collection as `textbench`. This table is the same fifty billion rows in the shape
-- SearchBench's ClickHouse adapter creates, so the benchmark's queries run here unchanged once
-- `otel_logs` is replaced with `searchbench`:
--
--     -- How often the checkout fails, as a phrase and not as three separate words.
--     SELECT count() FROM datasets.searchbench WHERE matchPhrase(Body, 'failed to place order')
--
-- WHAT DIFFERS FROM `textbench`, and why it is a table of its own:
--
--   * The text index stores token POSITIONS (`support_phrase_search = 1`), so matchPhrase() is
--     answered by the index. Phrase queries are a fifth of SearchBench; TextBench has none.
--   * Posting lists are compressed with PFOR (`posting_list_codec = 'pfor'`). It is declared
--     explicitly rather than inherited from the server's default, which has changed between
--     releases. On the first five million rows it made the index 16% smaller than no codec.
--   * `Timestamp` is a DateTime, whole seconds, as in the benchmark's own schema, and the
--     millisecond `TimestampTime` column is not loaded. Nanosecond time is in `textbench`.
--
-- The index is about 60% larger than one without positions (65.7 against 41.2 MiB per five
-- million rows, both PFOR).
--
-- The index preprocessor lowercases both the stored tokens and the search terms. So use the
-- token functions against the RAW column - hasToken(Body, ...), hasAnyTokens, hasAllTokens,
-- matchPhrase. Writing lower(Body) yourself hides the column from the index and reads every
-- body. Proximity search and BM25 ranking are outside what this index does. SearchBench marks
-- those 22 queries UNSUPPORTED for ClickHouse.
--
-- The sort key is the benchmark's, (ServiceName, Timestamp). The column names are
-- OpenTelemetry's CamelCase rather than this collection's snake_case, kept so the published
-- queries run as written.
-- Source: s3://public-pme/text_bench/, 50 Parquet files of a billion rows. Apache-2.0.
ATTACH TABLE datasets.searchbench UUID 'b077abb8-5d6d-51af-af5e-adfd797e10ba'
(
    Timestamp DateTime CODEC(Delta, ZSTD(1)) COMMENT 'UTC, whole seconds - the benchmark truncates the source nanoseconds',
    TraceId String CODEC(ZSTD(1)),
    SpanId String CODEC(ZSTD(1)),
    TraceFlags UInt8,
    SeverityText LowCardinality(String) CODEC(ZSTD(1)),
    SeverityNumber UInt8,
    ServiceName LowCardinality(String) CODEC(ZSTD(1)),
    Body String CODEC(ZSTD(1)) COMMENT 'The log message. This is the full-text indexed field.',
    ResourceSchemaUrl LowCardinality(String) CODEC(ZSTD(1)),
    ResourceAttributes Map(LowCardinality(String), String) CODEC(ZSTD(1)),
    ScopeSchemaUrl LowCardinality(String) CODEC(ZSTD(1)),
    ScopeName String CODEC(ZSTD(1)),
    ScopeVersion LowCardinality(String) CODEC(ZSTD(1)),
    ScopeAttributes Map(LowCardinality(String), String) CODEC(ZSTD(1)),
    LogAttributes Map(LowCardinality(String), String) CODEC(ZSTD(1)),
    -- The benchmark's index, plus the codec made explicit.
    INDEX text_idx(Body) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lower(Body),
                                   support_phrase_search = 1, posting_list_codec = 'pfor')
)
ENGINE = MergeTree
ORDER BY (ServiceName, Timestamp)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200,
         allow_experimental_text_index_phrase_search = 1,
         min_bytes_for_full_part_storage = 1073741824;
