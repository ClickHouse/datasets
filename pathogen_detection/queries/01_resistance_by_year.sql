-- The spread of carbapenem resistance: the share of Klebsiella and E. coli isolates carrying a
-- carbapenemase gene (KPC, NDM, OXA-48-like, VIM, IMP), by year of collection.
SELECT
    collection_year,
    organism_group,
    count() AS isolates,
    round(countIf(arrayExists(g -> match(g, '^bla(KPC|NDM|OXA-48|OXA-181|OXA-232|VIM|IMP)'), amr_genotypes)) / isolates * 100, 1) AS pct_carbapenemase
FROM datasets.pathogen_isolates
WHERE organism_group IN ('Klebsiella', 'Escherichia_coli_Shigella') AND collection_year BETWEEN 2005 AND 2025
GROUP BY collection_year, organism_group
ORDER BY organism_group, collection_year;
