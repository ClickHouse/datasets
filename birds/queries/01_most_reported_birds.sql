-- The birds people report most often, worldwide.
SELECT vernacularname, species, count() AS observations, sum(individualcount) AS individuals
FROM birds
WHERE vernacularname != ''
GROUP BY vernacularname, species
ORDER BY observations DESC
LIMIT 1000;
