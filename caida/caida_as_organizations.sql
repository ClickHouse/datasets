-- Which organisation each AS belongs to, monthly since April 2004.
--
-- CAIDA builds this by parsing the five RIRs' whois dumps and clustering the records that name the
-- same organisation, which is the only way to answer "how many ASes does this company run" - the
-- registries themselves have no cross-registry notion of a company.
--
-- org_id joins to caida_organizations for the name and country. opaque_id is the registry's own
-- stable holder id, the same one that appears in datasets.rir_delegations.
ATTACH TABLE datasets.caida_as_organizations UUID 'ae0aba40-fcce-55ef-99e9-ad138e2042eb'
(
    asn UInt32,
    snapshot_date Date,
    as_name String,                             -- the AS's own name, e.g. 'LVLT-1'
    org_id String,                              -- joins to caida_organizations.org_id
    changed Nullable(Date),                     -- when the registry record last changed
    opaque_id String,                           -- the registry's stable holder id
    source LowCardinality(String)               -- ARIN, RIPE, APNIC, LACNIC, AFRINIC
)
ENGINE = MergeTree
ORDER BY (asn, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
