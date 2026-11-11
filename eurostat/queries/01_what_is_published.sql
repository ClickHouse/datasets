-- The biggest datasets in the collection, and what they are called.
--
-- Eight thousand datasets is the first problem with Eurostat: knowing that the thing you want
-- exists. Search the title, then look at `dimensions` to see what you can filter on.
--
--     SELECT code, title FROM eurostat_datasets FINAL WHERE title ILIKE '%greenhouse gas%'
SELECT
    code,
    title,
    dimensions,
    formatReadableQuantity(observations) AS obs,
    formatReadableQuantity(series) AS ser,
    first,
    last
FROM eurostat_datasets FINAL
WHERE observations > 0
ORDER BY observations DESC
LIMIT 30;
