-- The most-written-about molecules, and the bridge out of chemistry into the literature.
--
-- `pubchem_references.pmid` is a PubMed identifier, which [`openalex`](../openalex/) and
-- [`crossref`](../crossref/) also carry - so a compound becomes a set of papers, which becomes
-- citations, institutions and funders.
--
-- The links are made by text mining and by depositor assertion, not by a curator reading the
-- paper, so this measures how often a molecule is *named*, which is why water, glucose and
-- ethanol rank where they do.
SELECT
    c.cid,
    c.title,
    c.formula,
    count() AS papers
FROM pubchem_references AS r
INNER JOIN pubchem_compounds AS c ON c.cid = r.cid
GROUP BY c.cid, c.title, c.formula
ORDER BY papers DESC
LIMIT 1000;
