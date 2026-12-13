-- How often each element appears in a measured crystal structure, and its commonest companions.
SELECT
    element,
    count() AS structures,
    round(100 * count() / (SELECT count() FROM datasets.cod_structures), 2) AS pct_of_all,
    countIf(mineral != '') AS in_minerals,
    topKArray(4)(arrayFilter(x -> x NOT IN (element, 'C', 'H', 'O', 'N'), elements)) AS companions
FROM datasets.cod_structures
ARRAY JOIN elements AS element
GROUP BY element
ORDER BY structures DESC
LIMIT 1000;
