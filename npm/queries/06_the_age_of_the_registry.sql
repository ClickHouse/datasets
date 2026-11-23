-- When npm's current code was published.
--
-- `published_at` is the upload time of the version carried here - the newest release of each
-- package - so this is not when packages were created but when they were last touched. A
-- package whose newest release is from 2016 has had nothing done to it in a decade and is
-- still installable, because npm does not remove things.
--
-- The shape to look for is how much of the registry's CODE sits in years nobody has
-- revisited, against how much of its PACKAGE COUNT does. They are different numbers, and the
-- gap is the difference between the long tail and the things people actually maintain.
SELECT toYear(published_at) AS year,
       count() AS packages,
       round(100 * count() / (SELECT count() FROM npm_packages WHERE published_at > '2009-01-01'), 1) AS pct_of_packages,
       formatReadableQuantity(sum(lines)) AS total_lines,
       round(100 * sum(lines) / (SELECT sum(lines) FROM npm_packages WHERE published_at > '2009-01-01'), 1) AS pct_of_lines,
       countIf(deprecated != '') AS deprecated
FROM npm_packages
WHERE published_at > '2009-01-01'
GROUP BY year
ORDER BY year;
