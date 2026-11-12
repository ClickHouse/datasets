-- Three ways into the database, and the one to use.
--
-- By name through the synonym table, which is what a human has; by InChIKey, which is what
-- another database has; by CID, which is what PubChem has. The InChIKey is the right join key
-- between datasets - it is a hash of the standard InChI, so it is canonical, fixed-length and
-- identical wherever the same structure is recorded. SMILES is not: two toolkits canonicalise
-- the same molecule differently.
--
-- The first fourteen characters are the skeleton. `startsWith` on them finds a compound
-- together with its salts, isotopes and stereoisomers, which is usually what "the same drug"
-- means.
SELECT
    c.cid,
    c.title,
    c.formula,
    round(c.monoisotopic_mass, 4) AS mass,
    c.inchikey,
    c.smiles
FROM pubchem_compounds AS c
WHERE c.inchikey LIKE 'RYYVLZVUVIJVGH%'
ORDER BY c.cid;
