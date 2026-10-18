-- What the gazetteer holds, by feature class.
--
-- The nine classes are A administrative, H water, L parks and areas, P populated places,
-- R roads, S spots and buildings, T mountains and rocks, U undersea, V forest. Each has its own
-- vocabulary of feature codes, which is what geonames_feature_codes describes - there is no
-- class-level description in the source, so this counts the codes rather than inventing one.
SELECT g.feature_class,
       count() AS places,
       uniqExact(g.feature_code) AS distinct_codes,
       countIf(g.population > 0) AS with_population,
       uniqExact(g.country_code) AS countries
FROM geonames AS g
GROUP BY g.feature_class
ORDER BY places DESC;
