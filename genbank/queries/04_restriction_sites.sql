-- A restriction-site census: how often the recognition sites of four classic enzymes occur per
-- megabase in the genomes of phages that infect E. coli against E. coli's own (complete circular
-- E. coli records and phage genomes over 20 kb; about 8 minutes, as it scans every base). Phages are
-- under pressure to lose the sites their hosts' restriction enzymes cut, and some depletion shows:
-- BamHI (GGATCC) sites are under half as frequent in the phages, GATC (Dam methylation, DpnI) about
-- 40% rarer; EcoRI and HindIII sites, by contrast, are more frequent.
SELECT
    if(division = 'PHG', 'E. coli phages', 'E. coli') AS genomes_of,
    count() AS genomes,
    round(sum(countSubstrings(sequence, 'GAATTC')) / sum(length) * 1e6, 1) AS ecori_per_mb,
    round(sum(countSubstrings(sequence, 'GGATCC')) / sum(length) * 1e6, 1) AS bamhi_per_mb,
    round(sum(countSubstrings(sequence, 'AAGCTT')) / sum(length) * 1e6, 1) AS hindiii_per_mb,
    round(sum(countSubstrings(sequence, 'GATC')) / sum(length) * 1e6, 1) AS dpni_per_mb
FROM datasets.genbank_records
WHERE ((division = 'PHG' AND organism LIKE 'Escherichia phage %')
    OR (division = 'BCT' AND organism = 'Escherichia coli' AND topology = 'circular'))
  AND length > 20000
GROUP BY genomes_of;
