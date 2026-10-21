-- The most densely built counties, by how much ground their buildings cover.
--
-- `fips` is state+county, so this groups the whole country into its 3,000-odd counties. The
-- answer is dominated by the small dense ones - independent cities and the New York boroughs,
-- which are counties in their own right - because a county's area is in the denominator.
SELECT fips,
       any(state) AS state,
       count() AS buildings,
       round(sum(area_m2) / 1e6, 2) AS built_km2,
       round(avg(area_m2)) AS mean_building_m2,
       round(100.0 * countIf(occupancy = 'Commercial') / count(), 1) AS pct_commercial
FROM usa_structures
WHERE fips != ''
GROUP BY fips
HAVING buildings > 20000
ORDER BY built_km2 DESC
LIMIT 25;
