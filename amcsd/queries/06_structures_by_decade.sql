-- A century of mineral crystallography: structures published per decade, by journal.
-- The AMCSD reaches back to the first X-ray structure determinations of the 1910s and 1920s, most
-- of them from journals other than the four it covers in full.
SELECT
    intDiv(year, 10) * 10 AS decade,
    count() AS structures,
    countIf(journal = 'American Mineralogist') AS american_mineralogist,
    countIf(journal = 'The Canadian Mineralogist') AS canadian_mineralogist,
    countIf(journal = 'Physics and Chemistry of Minerals') AS phys_chem_minerals,
    countIf(journal = 'European Journal of Mineralogy') AS eur_j_mineralogy,
    uniqExactIf(mineral, mineral != '') AS mineral_species
FROM datasets.amcsd_structures
WHERE kind = 'standard' AND year IS NOT NULL
GROUP BY decade
ORDER BY decade;
