-- Which elements make minerals? The number of distinct mineral species whose formula contains
-- each element. Oxygen is in most of them, with hydrogen and silicon behind.
SELECT
    element,
    uniqExact(mineral) AS mineral_species,
    count() AS structures
FROM datasets.amcsd_structures
ARRAY JOIN elements AS element
WHERE kind = 'standard' AND mineral != ''
GROUP BY element
ORDER BY mineral_species DESC
LIMIT 1000;
