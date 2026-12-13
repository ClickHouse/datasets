-- Grep every line of every Perl distribution at once.
--
-- Two-argument `open` is the oldest footgun in Perl: `open(FH, $file)` takes the mode from the
-- start of the string, so a filename beginning with `>` truncates the file and one beginning
-- with `|` runs a command. The three-argument form has been the advice since 5.6 in 2000.
-- This finds the ones still shipping, with the file and line.
--
-- Swap the pattern for whatever you are looking for. Two hundred million lines is a scan, and
-- at this size a scan of one well-compressed column is seconds.
SELECT
    distribution,
    version,
    path,
    line_number,
    trim(BOTH ' ' FROM line) AS code
FROM cpan_lines
WHERE (path LIKE '%.pm' OR path LIKE '%.pl')
  AND match(line, '(^|[^A-Za-z0-9_$])open\s*\(?\s*[A-Z][A-Z0-9_]*\s*,\s*\$')
  AND line NOT LIKE '%#%open%'
ORDER BY distribution, path, line_number
LIMIT 1000;
