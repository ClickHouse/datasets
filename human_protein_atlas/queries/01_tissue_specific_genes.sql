-- The genes most specific to each tissue: for every tissue, the genes whose consensus expression
-- there is the highest multiple of their expression in the next tissue.
SELECT tissue, groupArray(10)(gene) AS most_specific_genes
FROM
(
    SELECT
        gene,
        argMax(sample, normalized) AS tissue,
        max(normalized) AS top,
        arraySort(groupArray(normalized))[-2] AS second,
        top / greatest(second, 1) AS fold
    FROM datasets.hpa_rna_expression
    WHERE dataset = 'tissue_consensus'
    GROUP BY gene
    HAVING top > 50
    ORDER BY fold DESC
)
GROUP BY tissue
ORDER BY tissue;
