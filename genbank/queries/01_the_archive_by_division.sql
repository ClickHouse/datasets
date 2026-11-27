-- What GenBank holds: records, bases and organisms per division, and when they were last touched.
SELECT
    division,
    count() AS records,
    formatReadableQuantity(sum(length)) AS bases,
    uniqExact(tax_id) AS organisms,
    round(median(length)) AS median_length,
    min(modified) AS oldest_modification
FROM datasets.genbank_records
GROUP BY division
ORDER BY sum(length) DESC;
