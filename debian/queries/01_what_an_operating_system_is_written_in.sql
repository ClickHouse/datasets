-- What a general-purpose operating system is actually written in, by the line.
--
-- Not a survey, not GitHub's language ranking weighted by whatever people push: the source of
-- every package in Debian unstable, which is the code that is on hundreds of millions of
-- machines. The answer is less fashionable than the ranking - C is still enormous, and a large
-- share of the total is not a programming language at all but documentation, translations and
-- build scaffolding.
--
-- Split by `archive` to keep the question honest. Upstream is what the projects wrote; Debian's
-- own packaging is a different corpus with different proportions and belongs in its own column.
SELECT
    language,
    sum(lines) AS total_lines,
    sumIf(lines, archive != 'debian') AS upstream_lines,
    sumIf(lines, archive = 'debian') AS debian_lines,
    count() AS files,
    uniqExact(package) AS packages
FROM debian_files
WHERE skipped = '' AND language != ''
GROUP BY language
ORDER BY total_lines DESC
LIMIT 1000;
