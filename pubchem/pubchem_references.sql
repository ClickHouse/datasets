-- Which papers mention which compound: PubChem's own literature links.
--
--     -- The most-written-about compounds.
--     SELECT c.title, count() AS papers
--     FROM datasets.pubchem_references AS r
--     INNER JOIN datasets.pubchem_compounds AS c ON c.cid = r.cid
--     GROUP BY c.title ORDER BY papers DESC LIMIT 20
--
-- `pmid` is a PubMed identifier, which is the bridge out of chemistry and into the literature -
-- and through [`openalex`](../openalex/) and [`crossref`](../crossref/) into citation counts,
-- institutions and funders.
--
-- The links are assigned by text mining and by depositor assertion, not by a curator reading
-- the paper, so a link means "this compound was named in this paper", not "this paper is about
-- this compound".
ATTACH TABLE datasets.pubchem_references UUID '2c714691-70ba-5777-ba7b-f7e1fcf440d2'
(
    cid UInt32,
    pmid UInt64                                 -- a PubMed ID; joins openalex and crossref
)
ENGINE = MergeTree
ORDER BY (cid, pmid)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
