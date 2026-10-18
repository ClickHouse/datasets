-- GeoNames joins the rest of the collection. Its country table carries ISO alpha-3, which is
-- what world_bank_wdi keys on, so "how many named places per million people" is one join away.
SELECT c.country_name,
       w.value AS population_wdi,
       count() AS named_places,
       round(count() / (w.value / 1e6), 1) AS places_per_million_people
FROM geonames AS g
INNER JOIN geonames_countries AS c ON c.iso = g.country_code
INNER JOIN world_bank_wdi AS w
        ON w.country_code = c.iso3 AND w.indicator_code = 'SP.POP.TOTL' AND w.year = 2022
WHERE w.value > 5e6
GROUP BY c.country_name, w.value
ORDER BY places_per_million_people DESC
LIMIT 20;
