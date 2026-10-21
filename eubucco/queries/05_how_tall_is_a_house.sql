-- How high people build, by country and by what the building is for.
--
-- The comparison only means something where both height and type are recorded, which is a
-- minority of countries - so the HAVING is doing real work here, not tidying. The gap between
-- residential and non-residential heights is a decent proxy for how a country zones: where
-- industry is pushed out of town, its buildings are low and wide.
SELECT country,
       countIf(type = 'residential') AS residential,
       round(avg(if(type = 'residential', height, NULL)), 1) AS residential_height_m,
       round(avg(if(type = 'non-residential', height, NULL)), 1) AS non_residential_height_m,
       round(median(if(type = 'residential', area_m2, NULL))) AS residential_median_m2,
       round(median(if(type = 'non-residential', area_m2, NULL))) AS non_residential_median_m2
FROM eubucco
WHERE height IS NOT NULL AND type IN ('residential', 'non-residential')
GROUP BY country
HAVING residential > 100000
ORDER BY residential_height_m DESC;
