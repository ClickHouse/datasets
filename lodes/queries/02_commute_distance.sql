-- How far Americans commute, by metropolitan area. Straight-line distance between the centroid
-- of the home block and the centroid of the workplace block, weighted by the number of jobs.
--
-- It is a lower bound on the real journey - nobody travels in a straight line - but it is
-- measured rather than surveyed, over every job in the country rather than a sample.
SELECT w.cbsaname AS metro,
       sum(o.S000) AS jobs,
       round(sum(o.S000 * greatCircleDistance(h.blklondd, h.blklatdd, w.blklondd, w.blklatdd)) / sum(o.S000) / 1000, 1) AS mean_km,
       round(quantileExactWeighted(0.5)(greatCircleDistance(h.blklondd, h.blklatdd, w.blklondd, w.blklatdd) / 1000, o.S000), 1) AS median_km
FROM lodes_od o
INNER JOIN lodes_xwalk w ON w.tabblk2020 = o.w_geocode
INNER JOIN lodes_xwalk h ON h.tabblk2020 = o.h_geocode
WHERE o.year = 2023 AND w.cbsa != '99999'
GROUP BY metro
HAVING jobs > 500000
ORDER BY median_km DESC
LIMIT 1000;
