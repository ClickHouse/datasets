-- What has ever been reported active against one protein.
--
-- `pubchem_assays.target_accessions` is what makes this dataset part of biology rather than a
-- chemical catalogue: an assay's target is a protein accession, which is a row of UniProt and a
-- gene and an organism. P00533 is the human EGF receptor.
--
-- **`outcome` is the depositing lab's verdict and not a threshold anyone agreed on.** The
-- cut-off between Active and Inactive differs between assays by orders of magnitude, so the
-- count below is "how often someone called this compound active", not a potency. Use it to find
-- chemistry worth looking at, not to rank it.
SELECT
    c.cid,
    c.title,
    c.formula,
    count() AS active_in_assays,
    uniqExact(b.aid) AS distinct_assays
FROM pubchem_bioactivity AS b
INNER JOIN pubchem_assays AS a ON a.aid = b.aid
INNER JOIN pubchem_compounds AS c ON c.cid = b.cid
WHERE has(a.target_accessions, 'P00533') AND b.outcome = 'Active' AND b.cid != 0
GROUP BY c.cid, c.title, c.formula
ORDER BY active_in_assays DESC
LIMIT 1000;
