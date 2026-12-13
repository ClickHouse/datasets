-- Where the records are: MRDS by country, and how much of each country's record is US-style complete (score A-C).
SELECT country,
       count() AS sites,
       round(100 * countIf(score IN ('A', 'B', 'C')) / count(), 1) AS pct_well_described,
       topK(3)(commod1[1]) AS top_first_listed_commodities
FROM usgs_mrds
GROUP BY country
ORDER BY sites DESC
LIMIT 1000;
