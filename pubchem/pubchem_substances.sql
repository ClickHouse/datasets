-- The depositor's view: one row per substance record, and the structure PubChem matched it to.
--
-- A **substance** (SID) is one organisation saying "we have had this in a tube"; a **compound**
-- (CID) is the normalised structure PubChem derived from it. Three hundred million SIDs collapse
-- onto a hundred and twenty million CIDs, and the mapping is many-to-one and sometimes absent -
-- a mixture, a polymer or an unparseable drawing gets no CID at all.
--
--     -- Who deposits the most, and how much of it is structurally new.
--     SELECT source, count() AS records, uniqExact(cid) AS structures
--     FROM datasets.pubchem_substances GROUP BY source ORDER BY records DESC LIMIT 20
--
-- `registry_id` is the depositor's own identifier - a CAS number, a vendor catalogue number, a
-- ChEMBL id - which is how to come into PubChem from an external list, and how to leave.
ATTACH TABLE datasets.pubchem_substances UUID 'f728c0a6-fdfc-531d-a9f2-ce6c3afdf9f3'
(
    sid UInt32,
    source LowCardinality(String),              -- the depositing organisation, as it names itself
    registry_id String,                         -- their identifier for it; often a CAS number
    cid UInt32                                  -- 0 where PubChem derived no structure
)
ENGINE = MergeTree
ORDER BY sid
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
