-- Which organisms the world keeps sequencing. The top of this list is a public-health report:
-- the species with tens of thousands of assemblies are the ones being tracked outbreak by
-- outbreak, not the ones anyone finds most interesting.
SELECT
    t.name AS species,
    t.superkingdom,
    count() AS assemblies,
    countIf(a.assembly_level = 'Complete Genome') AS complete,
    formatReadableQuantity(quantile(0.5)(a.genome_size)) AS median_size
FROM ncbi_assemblies a
JOIN ncbi_taxonomy t ON t.taxid = a.species_taxid
WHERE a.source = 'genbank' AND NOT a.historical
GROUP BY species, t.superkingdom
ORDER BY assemblies DESC LIMIT 1000;
