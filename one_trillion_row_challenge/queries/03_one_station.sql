-- One station out of a trillion rows. ORDER BY station makes this a seek rather than a scan, which
-- is the whole reason the sort key is what it is — about 2.4 billion rows read instead of a
-- thousand times that.
SELECT count() AS measurements,
       min(temperature) AS min,
       round(avg(temperature), 2) AS mean,
       max(temperature) AS max,
       round(stddevPop(temperature), 3) AS sigma
FROM one_trillion_row_challenge
WHERE station = 'Reykjavík';
