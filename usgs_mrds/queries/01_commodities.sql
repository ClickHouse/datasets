-- What MRDS records, commodity by commodity: how many sites name it as a primary commodity, and how many of those ever produced.
SELECT commodity,
       count() AS sites,
       countIf(dev_stat IN ('Producer', 'Past Producer')) AS producers,
       uniqExact(country) AS countries,
       bar(count(), 0, max(count()) OVER (), 40) AS chart
FROM usgs_mrds
ARRAY JOIN commod1 AS commodity
GROUP BY commodity
ORDER BY sites DESC
LIMIT 1000;
