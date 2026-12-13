-- Which simulation codes and exchange-correlation functionals the field uses.
-- Entries per code, with the share computed at each rung of Jacob's ladder (LDA, GGA, meta-GGA, hybrid).
SELECT
    program_name,
    count() AS entries,
    uniqExact(upload_id) AS uploads,
    round(100 * countIf(xc_functional_type = 'LDA') / count(), 1) AS lda_pct,
    round(100 * countIf(xc_functional_type = 'GGA') / count(), 1) AS gga_pct,
    round(100 * countIf(xc_functional_type = 'meta-GGA') / count(), 1) AS meta_gga_pct,
    round(100 * countIf(xc_functional_type = 'hybrid') / count(), 1) AS hybrid_pct,
    topK(3)(basis_set_type) AS basis_sets
FROM datasets.nomad_entries
WHERE program_name != ''
GROUP BY program_name
ORDER BY entries DESC
LIMIT 1000;
