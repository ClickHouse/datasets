-- The proteins solved most often: identical chain sequences that appear in the most PDB entries -
-- lysozyme, trypsin, HIV protease, carbonic anhydrase and the kinases of drug discovery campaigns,
-- each crystallised again and again with different ligands.
SELECT
    any(description) AS molecule,
    any(length) AS length,
    uniqExact(pdb_id) AS entries,
    min(pdb_id) AS example
FROM datasets.pdb_chains
WHERE molecule_type = 'protein' AND length > 50
GROUP BY sequence_md5
ORDER BY entries DESC
LIMIT 1000;
