-- The non-coding RNA world by type: how many distinct sequences of each RNA type, in how many
-- species, from how many expert databases, and how long they typically are.
SELECT
    x.rna_type,
    uniqExact(x.urs) AS sequences,
    uniqExact(x.tax_id) AS species,
    groupUniqArray(5)(x.database) AS databases,
    round(median(s.length)) AS median_length
FROM datasets.rnacentral_xrefs AS x
INNER JOIN datasets.rnacentral_sequences AS s ON s.urs = x.urs
GROUP BY x.rna_type
ORDER BY sequences DESC
LIMIT 1000;
