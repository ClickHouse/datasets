-- How much of npm is smaller than this comment.
--
-- npm's culture of very small packages is well known and usually argued about with
-- anecdotes. This is the distribution: how many packages fall in each size band, and what
-- share of the registry's total code each band holds.
--
-- `left-pad` was eleven lines. The question this answers is how typical that was.
SELECT band,
       count() AS packages,
       round(100 * count() / (SELECT count() FROM npm_packages), 1) AS pct_of_packages,
       formatReadableQuantity(sum(lines)) AS total_lines,
       round(100 * sum(lines) / (SELECT sum(lines) FROM npm_packages), 2) AS pct_of_lines,
       round(avg(files), 1) AS mean_files
FROM
(
    SELECT lines, files,
           multiIf(lines = 0, 'no readable lines at all',
                   lines < 50, 'under 50 lines',
                   lines < 250, '50 to 250',
                   lines < 1000, '250 to 1,000',
                   lines < 10000, '1,000 to 10,000',
                   lines < 100000, '10,000 to 100,000',
                   'over 100,000') AS band,
           multiIf(lines = 0, 0, lines < 50, 1, lines < 250, 2, lines < 1000, 3,
                   lines < 10000, 4, lines < 100000, 5, 6) AS ord
    FROM npm_packages
)
GROUP BY band, ord
ORDER BY ord;
