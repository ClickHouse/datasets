-- How to read a Eurostat series: the composite key, taken apart and named.
--
-- A row of a dataset is identified by its dimension values joined with commas -
-- 'A,CP_MEUR,B1GQ,DE' - in the order the dataset declares them, which is in
-- `eurostat_datasets.dimensions`. `eurostat_series.dims` is that string already split, and
-- `eurostat_codes` turns each code into English.
--
-- This is the query to run first against an unfamiliar dataset: it shows what the dimensions
-- are, what values they take, and what those values mean.
SELECT
    d.dimension,
    d.code,
    any(c.label) AS label,
    count() AS series_with_it
FROM
(
    SELECT arrayJoin(mapKeys(dims)) AS dimension, dims[dimension] AS code
    FROM eurostat_series WHERE dataset = 'NAMA_10_GDP'
) AS d
LEFT JOIN eurostat_codes AS c ON c.dimension = d.dimension AND c.code = d.code
GROUP BY d.dimension, d.code
ORDER BY d.dimension, series_with_it DESC
LIMIT 40;
