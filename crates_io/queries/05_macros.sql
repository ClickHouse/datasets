-- Rust's three kinds of macro, counted.
--
-- `macro_rules!` is the declarative kind, pattern-matching on syntax. A procedural macro is a
-- crate that runs at compile time and emits code - the `proc-macro = true` flag in its
-- manifest declares it. `#[derive(...)]` is how almost everyone consumes the second kind
-- without writing one.
--
-- The ratio between them is the story: derive is overwhelmingly the common case, because
-- `#[derive(Debug, Clone, Serialize)]` is a line anyone writes and a proc macro is a crate
-- somebody has to maintain.
SELECT construct,
       formatReadableQuantity(count()) AS occurrences,
       uniqExact(name) AS crates,
       round(100 * uniqExact(name) / (SELECT count() FROM crates_io_crates), 1) AS pct_of_crates
FROM
(
    SELECT name,
           multiIf(match(line, '^\\s*macro_rules!'),                 'macro_rules! (declarative)',
                   match(line, '^\\s*#\\[proc_macro'),               '#[proc_macro] (procedural)',
                   match(line, '^\\s*#\\[derive\\('),                '#[derive(...)]',
                   match(line, '^\\s*#\\[cfg\\('),                   '#[cfg(...)] (conditional compilation)',
                   match(line, '^\\s*#\\[test\\]'),                  '#[test]',
                   match(line, '\\bimpl\\s+.*\\s+for\\s+'),          'impl Trait for Type',
                   match(line, '^\\s*async\\s+fn\\b'),               'async fn',
                   '') AS construct
    FROM crates_io_lines
    WHERE endsWith(path, '.rs')
)
WHERE construct != ''
GROUP BY construct
ORDER BY count() DESC;
