-- Every name anyone has used for a compound: brand names, codenames, CAS numbers, catalogue
-- numbers, systematic names, and a great deal of noise.
--
--     SELECT synonym FROM datasets.pubchem_synonyms WHERE cid = 2519   -- caffeine
--
-- This is the filtered list, which is PubChem's own cleanup of the unfiltered one - it drops
-- the depositor strings that are plainly not names. It is still not a controlled vocabulary:
-- the same string can name several CIDs, and a CAS number sits beside a trade name with nothing
-- to distinguish them but their shape.
--
-- Searching it is how a human finds a compound. `WHERE synonym = 'aspirin'` is the query; a
-- LIKE across two hundred million rows is not.
ATTACH TABLE datasets.pubchem_synonyms UUID '65caf796-c40c-5f87-9ea2-fd755eda2718'
(
    cid UInt32,
    synonym String
)
ENGINE = MergeTree
-- The synonym leads: this table exists to be looked up by name. Its own ORDER BY makes an
-- equality search on a name a binary search rather than a scan.
ORDER BY (synonym, cid)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
