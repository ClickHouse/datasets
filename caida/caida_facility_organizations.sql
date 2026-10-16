-- The organisations that run the colocation facilities and exchanges, as PeeringDB lists them.
--
-- Not to be confused with caida_organizations, which is the organisation side of CAIDA's
-- AS-to-organisation mapping and comes from the RIRs' whois dumps. These two are different
-- populations from different sources that happen to share a word: this one is landlords and
-- exchange operators, that one is every holder of an AS number.
ATTACH TABLE datasets.caida_facility_organizations UUID '4c9de415-5825-5d7c-91ed-970b44a6f902'
(
    org_id Int64,
    snapshot Date,
    name String,
    address String,
    city String,
    state String,
    zipcode String,
    country LowCardinality(String),
    url String,
    pdb_org_id Int64
)
ENGINE = MergeTree
ORDER BY (org_id, snapshot)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
