-- The most argued-about three lines in programming.
--
-- Go has no exceptions. A function that can fail returns an error as its last value and the
-- caller checks it, which produces the pattern everybody either defends or complains about:
--
--     if err != nil {
--         return err
--     }
--
-- This counts how much of Go is that. `if err != nil` as a share of all non-blank Go lines
-- is a number people argue about with anecdotes; here it is measured over the whole
-- ecosystem, alongside what the body of the check actually does - returning unchanged,
-- wrapping with context, logging, or panicking.
SELECT shape,
       formatReadableQuantity(count()) AS occurrences,
       round(100 * count() / sum(count()) OVER (), 1) AS pct_of_checks
FROM
(
    SELECT multiIf(match(line, '^\\s*if\\s+err\\s*!=\\s*nil\\s*\\{\\s*$'),      'if err != nil {',
                   match(line, '^\\s*return\\s+err\\s*$'),                      'return err (unchanged)',
                   match(line, '^\\s*return\\s+.*fmt\\.Errorf'),                'return fmt.Errorf (wrapped)',
                   match(line, '^\\s*return\\s+.*errors\\.(Wrap|New)'),         'return errors.Wrap / New',
                   match(line, '^\\s*panic\\('),                                'panic(',
                   match(line, '^\\s*log\\.(Fatal|Panic)'),                     'log.Fatal / log.Panic',
                   match(line, '^\\s*_\\s*=\\s*err\\s*$|^\\s*_,\\s*_\\s*='),    'error deliberately discarded',
                   '') AS shape
    FROM go_lines
    WHERE endsWith(path, '.go')
      AND (position(line, 'err') > 0 OR position(line, 'panic(') > 0)
)
WHERE shape != ''
GROUP BY shape
ORDER BY count() DESC;
