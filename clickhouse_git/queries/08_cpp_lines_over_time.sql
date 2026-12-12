-- Lines of C++ code over time. Totals at the end of every month and the lines added and deleted in
-- it, for code, comments and blocks - lines holding nothing but an opening brace.
--
-- The scope is the `.h` and `.cpp` files under `src/` and, before the 2020 move, `dbms/`. Generated
-- files are left out: the `*.generated.cpp` tables (the gperf TLD list alone is 110,000 lines), the
-- ANTLR output under `generated/`, and the ANTLR parser and lexer of the experimental parser that
-- lived in `src/Parsers/New/` from 2020 to 2021.
--
-- Code and comment totals are scc's counts on the tree master pointed at on the month's last
-- snapshot, so they are exact; braces count as code there. Blocks are a running sum over every
-- changed line, which stays within about 2% of the tree because git-import skips merge commits.
--
-- Additions and deletions leave out massive commits, more than 5,000 changed lines in scope: 102 of
-- them, about a tenth of all churn. They are mostly mechanical - reverts of merges and their
-- reverts, moving files, linter runs, documentation moved into the source - and a single one
-- would dwarf a normal month. Change `massive_commit_lines` to move the line.
WITH
    '^(src|dbms)/.+\\.(h|cpp)$' AS cpp_source,
    '\\.generated\\.|/generated/|/Parsers/New/ClickHouse(Lexer|Parser)' AS generated,
    5000 AS massive_commit_lines,
    massive_commits AS
    (
        SELECT commit_hash FROM clickhouse_line_changes
        WHERE match(path, cpp_source) AND NOT match(path, generated)
        GROUP BY commit_hash HAVING count() > massive_commit_lines
    ),
    totals AS
    (
        SELECT toStartOfMonth(time) AS month, sum(code) AS code, sum(comments) AS comments
        FROM clickhouse_files
        WHERE time IN (SELECT max(time) FROM clickhouse_files GROUP BY toStartOfMonth(time))
          AND match(path, cpp_source) AND NOT match(path, generated)
        GROUP BY month
    ),
    changes AS
    (
        SELECT toStartOfMonth(time) AS month,
               sumIf(sign, line = '{') AS blocks_net,
               countIf(commit_hash NOT IN massive_commits AND sign = 1 AND line_type IN ('Code', 'Punct')) AS code_added,
               countIf(commit_hash NOT IN massive_commits AND sign = -1 AND line_type IN ('Code', 'Punct')) AS code_deleted,
               countIf(commit_hash NOT IN massive_commits AND sign = 1 AND line_type = 'Comment') AS comments_added,
               countIf(commit_hash NOT IN massive_commits AND sign = -1 AND line_type = 'Comment') AS comments_deleted,
               countIf(commit_hash NOT IN massive_commits AND sign = 1 AND line = '{') AS blocks_added,
               countIf(commit_hash NOT IN massive_commits AND sign = -1 AND line = '{') AS blocks_deleted
        FROM clickhouse_line_changes
        WHERE match(path, cpp_source) AND NOT match(path, generated)
        GROUP BY month
    )
SELECT month, code, comments,
       sum(blocks_net) OVER (ORDER BY month ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS blocks,
       code_added, code_deleted, comments_added, comments_deleted, blocks_added, blocks_deleted
FROM totals ANY LEFT JOIN changes USING (month)
ORDER BY month
FORMAT Chart
SETTINGS chart_y = 'code, comments, blocks';
