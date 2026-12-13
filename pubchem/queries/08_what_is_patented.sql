-- Which molecules are most heavily claimed, and where.
--
-- A patent identifier here is in the format the offices share - 'US-9943513-B1' - so the
-- jurisdiction is the first two characters and needs no lookup table.
--
-- A compound appearing in thousands of filings is usually a reagent or a scaffold rather than
-- an invention: the claim is to something made with it.
SELECT
    c.title,
    c.formula,
    count() AS filings,
    uniqExact(substring(p.patent, 1, 2)) AS jurisdictions,
    topK(3)(substring(p.patent, 1, 2)) AS mostly
FROM pubchem_patents AS p
INNER JOIN pubchem_compounds AS c ON c.cid = p.cid
GROUP BY c.title, c.formula
ORDER BY filings DESC
LIMIT 1000;
