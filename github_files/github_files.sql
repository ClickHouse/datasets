-- Every file of 10.9 billion in GitHub repository archives: path, size and full content, binary included.
--
-- The contents of repository archives (the .zip GitHub serves for a branch), one row per file,
-- text and binary alike. Copied from a ClickHouse Cloud service (AI_CH_* in config.env) where it
-- was built; there is no upstream to reload it from, so it is a fixed snapshot. 472 TiB of file
-- contents: 9.03 billion files (149 TiB) are valid UTF-8, the other 1.89 billion (323 TiB) are
-- not - images, archives, binaries, fonts, data.
--
--     SELECT path, size
--     FROM datasets.github_files
--     WHERE path LIKE '/ClickHouse@ClickHouse.zip::%' AND hasToken(content, 'MergeTreeData')
--     LIMIT 20
--
-- `path` is '/<owner>@<repository>.zip::<repository>-<branch>/<path inside the repository>', so a
-- repository is a prefix and, path being the sort key, one range. Each file keeps the license of
-- the repository it came from; the table says nothing about which that is.
ATTACH TABLE datasets.github_files UUID '3ff4754b-86ed-57dc-9648-7dd1aade02f2'
(
    path String,
    size UInt64,                                -- bytes, = length(content)
    content String,                             -- the file, byte for byte; not necessarily text
    sha1 FixedString(20),                       -- SHA1(content), binary: hex(sha1) to print it
    is_valid_utf8 UInt8,                        -- isValidUTF8(content): 1 for text, mostly

    -- Full-text search over `content`, case-insensitively: `hasToken(content, 'Identifier')`,
    -- `hasAllTokens`, `hasAnyTokens`.
    --
    -- ONLY FILES OF AT MOST 1 MiB THAT ARE VALID UTF-8 ARE INDEXED, and the index answers for the
    -- whole table: a hasToken() search does not see a file it skipped. Binary content tokenised on
    -- non-alphanumerics is noise that would be most of the index, and so are the multi-megabyte
    -- text files (minified bundles, data dumps). To search those, use position() or LIKE with
    -- `size > 1048576` or `NOT is_valid_utf8` - they read the column, so narrow by path first.
    INDEX content_text(content) TYPE text(tokenizer = 'splitByNonAlpha',
        preprocessor = if(isValidUTF8(content) AND length(content) <= 1048576, lowerUTF8(content), '')) GRANULARITY 1
)
ENGINE = MergeTree
-- No PARTITION BY (see the top-level README). The source's own order.
ORDER BY path
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
