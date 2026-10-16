-- CAIDA's inferred AS relationships: who is whose customer, and who peers with whom.
--
-- The internet's routing graph is public; its *commercial* structure is not. Nobody publishes
-- their transit contracts. CAIDA infers them from BGP paths - a path that goes up to a tier and
-- back down implies a customer-provider edge at each end, a path that stays flat implies a peering
-- - and has done so continuously since January 1998. That inference is the standard input to
-- nearly every piece of work on internet topology, and this is the whole series of it.
--
-- relationship is the file's own encoding: -1 means as1 is the *provider* of as2, and 0 means the
-- two are peers. There is no explicit customer-provider direction column because the sign already
-- carries it; reversing as1 and as2 would change the claim.
--
-- Two serials, both kept. serial-1 runs from 1998 and infers from RouteViews alone; serial-2 runs
-- from December 2015, adds a 'source' per edge and a different algorithm. They disagree, on
-- purpose, and a query that unions them without filtering on serial is comparing two methods.
ATTACH TABLE datasets.caida_as_relationships UUID 'a5532e88-a80b-5015-8713-f04ddb0de6f5'
(
    serial UInt8,                               -- 1 or 2; the two inference series
    as1 UInt32,
    as2 UInt32,
    snapshot_date Date,                         -- the dated file this row came from
    relationship Int8,                          -- -1: as1 is as2's provider; 0: as1 and as2 peer
    source LowCardinality(String)               -- serial-2 only ('bgp', ...); '' for serial-1
)
ENGINE = MergeTree
ORDER BY (as1, as2, snapshot_date, serial)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
