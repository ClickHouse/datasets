-- The submitters. A few hundred of them account for most of the archive, and the shape of the list
-- is the shape of genomics funding: national public-health labs doing pathogen surveillance at the
-- top, sequencing centres and consortia below them.
SELECT
    asm_submitter,
    count() AS assemblies,
    uniqExact(species_taxid) AS species,
    formatReadableQuantity(sum(genome_size)) AS total_bases,
    min(seq_rel_date) AS first,
    max(seq_rel_date) AS latest
FROM ncbi_assemblies
WHERE source = 'genbank' AND NOT historical AND asm_submitter != ''
GROUP BY asm_submitter ORDER BY assemblies DESC LIMIT 1000;
