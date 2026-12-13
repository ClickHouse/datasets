-- What the world sequences: the organisms with the most data in the Sequence Read Archive, by
-- total bases. Humans and mice lead, and "metagenome" entries - samples of whole communities,
-- from guts to soils - are a large share of the rest.
SELECT
    organism,
    count() AS runs,
    uniqExact(sra_study) AS studies,
    formatReadableQuantity(sum(mbases) * 1e6) AS bases,
    topK(3)(assay_type) AS main_assays
FROM datasets.sra_runs
GROUP BY organism
ORDER BY sum(mbases) DESC
LIMIT 1000;
