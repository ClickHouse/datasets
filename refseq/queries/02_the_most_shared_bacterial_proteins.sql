-- WP_ proteins each stand for one identical amino-acid sequence wherever it occurs across bacterial
-- genomes. Which kinds of protein have the most distinct WP_ sequences - the most variety - and how
-- long they are: transposases and transporters lead.
SELECT
    arrayFirst(q -> q.name = 'product', arrayFirst(f -> f.key = 'Protein', features).qualifiers).value AS product,
    count() AS distinct_sequences,
    round(median(length)) AS median_length,
    uniqExact(organism) AS organisms_named
FROM datasets.refseq_protein
WHERE startsWith(accession, 'WP_')
GROUP BY product
ORDER BY distinct_sequences DESC
LIMIT 1000;
