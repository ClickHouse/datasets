-- Assemblies that are not the species they claim to be. NCBI computes average nucleotide identity
-- against the type strain that defines each name; below about 95% the genome belongs to a
-- different species than the one on the label. These are the records that quietly poison any
-- analysis that trusts the organism name.
SELECT
    species_name AS declared,
    best_match_species_name AS actually_closest_to,
    count() AS assemblies,
    round(avg(declared_type_ani), 2) AS avg_ani_to_declared,
    round(avg(best_match_type_ani), 2) AS avg_ani_to_best
FROM ncbi_ani
WHERE taxonomy_check_status != 'OK'
  AND declared_type_ani IS NOT NULL AND best_match_type_ani IS NOT NULL
  AND species_name != best_match_species_name
GROUP BY declared, actually_closest_to
ORDER BY assemblies DESC LIMIT 1000;
