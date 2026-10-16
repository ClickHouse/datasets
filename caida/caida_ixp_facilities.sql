-- Which exchanges are present in which colocation facilities. The join between caida_ixps and
-- caida_facilities, and the reason an exchange can be in twenty buildings at once.
ATTACH TABLE datasets.caida_ixp_facilities UUID 'e15ea1b8-2863-5234-b6c1-09e8607a2bed'
(
    ix_id UInt32,
    fac_id UInt32,
    snapshot Date
)
ENGINE = MergeTree
ORDER BY (ix_id, fac_id, snapshot)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
