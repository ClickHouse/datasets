-- Which patents claim which compound.
--
--     SELECT patent FROM datasets.pubchem_patents WHERE cid = 2244 LIMIT 20   -- aspirin
--
-- The patent identifier is in the format the patent offices share - 'US-9943513-B1',
-- 'EP-2654777-A2' - so the country, the number and the kind code are all in the string and
-- `startsWith(patent, 'US-')` is the jurisdiction filter.
--
-- Six gigabytes of this, and it is the part of PubChem that answers commercial questions:
-- what has been claimed around a scaffold, and by how many filings.
ATTACH TABLE datasets.pubchem_patents UUID '8b17bfa5-a5c5-5b17-8cd1-83477d0175dd'
(
    cid UInt32,
    patent String                               -- 'US-9943513-B1'
)
ENGINE = MergeTree
ORDER BY (cid, patent)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
