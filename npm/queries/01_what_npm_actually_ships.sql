-- npm publishes build output, not source, and this is how much.
--
-- Every other registry in this collection distributes what the author wrote. npm distributes
-- whatever `npm publish` was told to include, and for a large share of the registry that is
-- the OUTPUT of a build: a bundle produced by webpack or esbuild, JavaScript transpiled from
-- TypeScript that is not itself shipped, and `.d.ts` declaration files generated from it.
--
-- `minified` is the giveaway and is measured rather than guessed: a file whose mean line is
-- over 500 characters has had its newlines taken out. Real source does not look like that.
SELECT kind,
       formatReadableQuantity(sum(lines)) AS total_lines,
       round(100 * sum(lines) / (SELECT sum(lines) FROM npm_files WHERE skipped = ''), 1) AS pct_of_lines,
       uniqExact(name) AS packages,
       formatReadableSize(sum(size)) AS bytes
FROM
(
    SELECT name, lines, size,
           multiIf(match(path, '\\.min\\.(js|css|mjs)$'),        'minified by name (.min.js)',
                   lines > 0 AND size / lines > 500,              'minified by shape (>500 chars a line)',
                   endsWith(path, '.d.ts'),                       'generated type declarations',
                   match(path, '(^|/)(dist|build|lib|umd|esm|cjs)/'), 'in a dist/ or build/ directory',
                   match(path, '(^|/)(src|source)/'),             'in a src/ directory',
                   'everything else') AS kind
    FROM npm_files
    WHERE skipped = '' AND lines > 0
)
GROUP BY kind
ORDER BY sum(lines) DESC;
