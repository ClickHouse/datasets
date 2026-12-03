-- C and C++ source code from GitHub: 1.68 billion files of 2.64 million repositories.
--
-- Every file with a C or C++ extension (.h, .c, .cpp, .hpp, .cc, .cxx, .hxx, .c++, .h++) of the
-- default branch of each repository, with its full text. Copied from a ClickHouse Cloud service
-- (AI_CH_* in config.env) where it was built from repository archives; there is no upstream to
-- reload it from, so it is a fixed snapshot.
--
--     SELECT org, repo, file_path, file_name, num_lines
--     FROM datasets.cpp
--     WHERE hasToken(content, 'MergeTreeData')
--     ORDER BY num_lines DESC LIMIT 20
--
-- Each file keeps the license of the repository it came from; the table says nothing about
-- which that is. Many are vendored copies, so the same file (`sha1`) recurs across repositories:
-- group by sha1 before counting "how much code".
ATTACH TABLE datasets.cpp UUID '6b39a38f-c15c-50eb-a2df-862b69efced7'
(
    org LowCardinality(String),                 -- the GitHub user or organisation
    repo LowCardinality(String),
    branch LowCardinality(String),              -- the branch the archive was taken from: 'master', 'main', ...
    size UInt64,                                -- bytes, = length(content)
    num_lines UInt32,
    num_nonempty_lines UInt32,
    file_path String,                           -- the directory inside the repository, '' at its root
    file_name String,
    ext LowCardinality(String),                 -- 'h', 'c', 'cpp', ... lowercase, without the dot
    sha1 FixedString(20),                       -- SHA1(content), binary: hex(sha1) to print it
    content String,

    -- Full-text search over `content`, case-insensitively: `hasToken(content, 'Identifier')`,
    -- `hasAllTokens`, `hasAnyTokens`. Splitting on non-alphanumerics makes an identifier one token
    -- (`snake_case` is two: snake, case).
    --
    -- ONLY FILES OF AT MOST 1 MiB THAT ARE VALID UTF-8 ARE INDEXED, and the index answers for the
    -- whole table: a hasToken() search does not see a file it skipped. The larger files are mostly
    -- generated - amalgamations, embedded resources, lookup tables of numbers - whose vocabulary
    -- would dominate the index. To search them, use position() or LIKE with `size > 1048576`.
    INDEX content_text(content) TYPE text(tokenizer = 'splitByNonAlpha',
        preprocessor = if(isValidUTF8(content) AND length(content) <= 1048576, lowerUTF8(content), '')) GRANULARITY 1
)
ENGINE = MergeTree
-- No PARTITION BY (see the top-level README). The source's own order: a repository is one range.
ORDER BY (org, repo, file_path, file_name)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
