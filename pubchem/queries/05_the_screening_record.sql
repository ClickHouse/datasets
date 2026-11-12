-- The shape of high-throughput screening: how big the campaigns are and how much comes back
-- active.
--
-- A primary screen tests a library against one target and calls a fraction of a percent active;
-- a confirmatory assay re-tests those few at several doses and calls most of them active. Both
-- are rows of pubchem_assays, and the hit rate is what tells them apart - so an analysis that
-- pools them is measuring the mixture of assay types, not the chemistry.
SELECT
    outcome_type,
    count() AS assays,
    formatReadableQuantity(sum(tested_sids)) AS substances_tested,
    round(median(tested_sids)) AS median_size,
    round(sum(active_sids) * 100.0 / sum(tested_sids), 2) AS hit_rate_pct
FROM pubchem_assays
WHERE tested_sids > 0
GROUP BY outcome_type
ORDER BY sum(tested_sids) DESC;
