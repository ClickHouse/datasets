-- A restriction-site census: how often the recognition sites of four classic enzymes occur per
-- megabase in phage genomes against bacterial ones. Phages are known to avoid the sites of the
-- enzymes their hosts carry - the depletion shows up directly in the counts.
SELECT
    division,
    count() AS genomes,
    round(sum(countSubstrings(sequence, 'GAATTC')) / sum(length) * 1e6, 1) AS ecori_per_mb,
    round(sum(countSubstrings(sequence, 'GGATCC')) / sum(length) * 1e6, 1) AS bamhi_per_mb,
    round(sum(countSubstrings(sequence, 'AAGCTT')) / sum(length) * 1e6, 1) AS hindiii_per_mb,
    round(sum(countSubstrings(sequence, 'GATC')) / sum(length) * 1e6, 1) AS dpni_per_mb
FROM datasets.genbank_records
WHERE division IN ('PHG', 'BCT') AND topology = 'circular' AND length > 20000
GROUP BY division;
