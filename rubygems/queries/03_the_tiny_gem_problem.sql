-- How much of RubyGems is nearly nothing.
--
-- About 1% of the registry is EMPTY - a gem published with no files in it at all, usually a
-- name somebody reserved and never used. Those are the first row here and they are a real
-- property of RubyGems rather than a gap in this dataset: their `data.tar.gz` contains zero
-- members, checked against the archives.
--
-- Above them is the usual long tail. The point is the `pct_of_lines` column: the bands
-- holding most of the GEMS hold almost none of the CODE.
SELECT band,
       count() AS gems,
       round(100 * count() / (SELECT count() FROM rubygems_gems), 1) AS pct_of_gems,
       formatReadableQuantity(sum(lines)) AS total_lines,
       round(100 * sum(lines) / (SELECT sum(lines) FROM rubygems_gems), 2) AS pct_of_lines,
       round(avg(files), 1) AS mean_files
FROM
(
    SELECT lines, files,
           multiIf(files = 0, 'empty gem: no files at all',
                   lines < 100, 'under 100 lines',
                   lines < 500, '100 to 500',
                   lines < 2000, '500 to 2,000',
                   lines < 20000, '2,000 to 20,000',
                   'over 20,000') AS band,
           multiIf(files = 0, 0, lines < 100, 1, lines < 500, 2,
                   lines < 2000, 3, lines < 20000, 4, 5) AS ord
    FROM rubygems_gems
)
GROUP BY band, ord
ORDER BY ord;
