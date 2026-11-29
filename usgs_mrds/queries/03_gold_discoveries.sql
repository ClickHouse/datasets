-- Gold rushes in the record: MRDS sites with gold as a primary commodity, by the decade they were discovered.
SELECT intDiv(disc_yr, 10) * 10 AS decade,
       count() AS gold_sites,
       topK(3)(state) AS states,
       bar(count(), 0, 1200, 40) AS chart
FROM usgs_mrds
WHERE has(commod1, 'Gold') AND disc_yr BETWEEN 1800 AND 2010
GROUP BY decade
ORDER BY decade;
