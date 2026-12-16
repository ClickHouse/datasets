-- Every whole number in English Wikipedia, and how often each one is written. A remake from the
-- wikitext of Josef Grahn's chart at https://wiki-numbers.grahn.dev/ (its "Article body" view:
-- whole numbers in running text, lists, tables, infoboxes and captions, in every way of writing
-- them).
--
-- One dot a number on the original, log-log; here one tile a patch of that plane, shaded by how
-- many distinct numbers fall in it. The curve falls away from 1 roughly as a power law, the
-- years stand up out of it as a wall that ends abruptly after this one (2025 is written 8.3
-- million times, 2030 88 thousand), round numbers sit above their neighbours (5000 is written
-- 180 times as often as 4999), and the flat band along the bottom is the numbers written
-- only once or twice.
--
-- The original counts rendered text; this is the source, so what a reader never sees has to be
-- removed first: comments, <ref> footnotes, citation and coordinate templates, URLs, category
-- and file links, HTML attributes and image sizes. Templates are not expanded, so a number an
-- infobox computes is not here and one it is passed is. 0 is left out because it has no
-- logarithm; "1,234" is one thousand two hundred and thirty-four, and decimals are skipped.
--
-- This reads the text of every English article, about 125 GiB, and takes three minutes or so.
-- For a quicker look, add `AND title < 'B'`: the table is sorted by title, so that reads a
-- contiguous fifth of it.
WITH counts AS
(
    SELECT toUInt64(replaceAll(token, ',', '')) AS number, count() AS occurrences
    FROM wikipedia
    ARRAY JOIN extractAll(
        replaceRegexpAll(text,
            '(?s)<!--.*?-->|<ref[^>/]*/>|(?s)<ref[^>]*>.*?</ref>'
            || '|\\{\\{\\s*(?i:cite|citation|coord|sfn|harv)[^{}]*\\}\\}'
            || '|https?://[^\\s|\\]}<]+|\\[\\[(?i:category|file|image):[^\\]]*\\]\\]'
            || '|[a-z-]+\\s*=\\s*"[^"]*"|[0-9]+\\s*px',
            ' '),
        '[0-9]+(?:,[0-9]{3})*(?:\\.[0-9]+)?') AS token
    WHERE wiki = 'enwiki' AND namespace = 0 AND redirect = ''
      AND position(token, '.') = 0
      AND length(token) <= 18
    GROUP BY number
)
SELECT round(log10(number), 2) AS log10_number,
       round(log10(occurrences), 2) AS log10_occurrences,
       count() AS numbers
FROM counts
WHERE number > 0
GROUP BY log10_number, log10_occurrences
ORDER BY log10_number, log10_occurrences
FORMAT Chart
SETTINGS chart_type = 'heatmap', chart_value = 'numbers';
