-- Every internet exchange point CAIDA knows of, per snapshot, merged from PeeringDB and Packet
-- Clearing House. An IXP is where networks meet to exchange traffic without paying transit for
-- it, so this table and caida_ixp_members together are the map of who is physically in a position
-- to peer with whom.
ATTACH TABLE datasets.caida_ixps UUID '903481e1-a086-5b45-9e13-e98a6a5cacea'
(
    ix_id UInt32,                               -- CAIDA's own id; joins to caida_ixp_members
    snapshot Date,                              -- first day of the snapshot's month
    name String,
    region LowCardinality(String),
    country LowCardinality(String),
    city String,
    geo_id Int64,                               -- GeoNames id; joins to caida_locations
    alternatenames Array(String),
    sources Array(String),                      -- 'pdb' (PeeringDB), 'pch' (Packet Clearing House)
    prefixes_v4 Array(String),                  -- the exchange's own peering LAN prefixes
    prefixes_v6 Array(String),
    pch_id Int64,                               -- -1 where that source did not have one
    pdb_id Int64,
    pdb_org_id Int64,
    org_id Int64,                               -- joins to caida_facility_organizations
    url String
)
ENGINE = MergeTree
ORDER BY (ix_id, snapshot)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
