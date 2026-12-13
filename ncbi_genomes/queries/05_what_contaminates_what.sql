-- Foreign DNA, by what was claimed and what was found. Every row is a case of one branch of life
-- turning up inside an assembly of another: human reads in a parasite, the lab's E. coli in a
-- plant, sequencing adaptors in everything. Ordered by how many bases of it there are.
SELECT
    asserted_division AS claimed,
    top_inferred_division AS found,
    count() AS assemblies,
    formatReadableQuantity(sum(total_contaminant_length)) AS contaminant_bases,
    round(100 * avg(fraction_contaminated), 2) AS avg_pct_contaminated
FROM ncbi_fcs
WHERE source = 'genbank' AND total_contaminant_length > 0 AND asserted_division != top_inferred_division
GROUP BY claimed, found
ORDER BY sum(total_contaminant_length) DESC LIMIT 1000;
