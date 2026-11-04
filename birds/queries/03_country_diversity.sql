-- Which countries report the most distinct species, and how much observing goes on there.
SELECT countrycode, uniqExact(species) AS species, count() AS observations, uniqExact(recordedby) AS observers
FROM birds
WHERE countrycode != ''
GROUP BY countrycode
ORDER BY species DESC
LIMIT 1000;
