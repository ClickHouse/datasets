-- How much of what is "known" about gene function rests on an experiment? GO annotations by
-- species and evidence class: experimental, phylogenetic, curated from literature, or electronic.
SELECT
    tax_ids[1] AS tax_id,
    count() AS annotations,
    round(countIf(evidence IN ('EXP', 'IDA', 'IPI', 'IMP', 'IGI', 'IEP', 'HTP', 'HDA', 'HMP', 'HGI', 'HEP')) / annotations * 100, 1) AS pct_experimental,
    round(countIf(evidence IN ('IBA', 'IBD', 'IKR', 'IRD')) / annotations * 100, 1) AS pct_phylogenetic,
    round(countIf(evidence = 'IEA') / annotations * 100, 1) AS pct_electronic,
    uniqExact(object_id) AS gene_products
FROM datasets.go_annotations
GROUP BY tax_id
ORDER BY annotations DESC
LIMIT 1000;
