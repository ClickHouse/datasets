-- MerkleMap's DNS records database, scan of 2024-10-22: one row per (hostname, record type) asked.
-- CC BY-NC-SA 4.0, MerkleMap: see LICENSE-merklemap.md. Redistributed under the same terms.
-- A row with error = '' is an answer; `values` is then the answer of the queried type, which may be
-- empty, and `cname` the CNAME chain the resolver followed to get it.
-- The table is sorted by registrable domain: WHERE domain = 'example.com' reads a few granules,
-- WHERE hostname = '...' alone reads the hostname column of the whole table.
ATTACH TABLE datasets.merklemap_dns UUID '509fd51c-1b97-52c7-b456-57bca0829687'
(
    domain String COMMENT 'Registrable domain of the hostname: cutToFirstSignificantSubdomain(hostname). The sort key - filter on this',
    hostname String COMMENT 'The name that was resolved, as MerkleMap found it in certificate transparency logs',
    type LowCardinality(String) COMMENT 'Record type asked for: A, AAAA, CAA, HTTPS, MX, NAPTR, NS, PTR, SOA, SRV, SVCB, TLSA, TXT',
    query_time DateTime64(9, 'UTC') COMMENT 'When MerkleMap asked',
    error LowCardinality(String) COMMENT 'Empty for an answer; otherwise the resolver''s error, e.g. Server Failure, Non-Existent Domain',
    values Array(String) COMMENT 'Records of the queried type, in presentation format (MX with its preference, SOA as one string, ...)',
    cname Array(String) COMMENT 'CNAME records returned alongside, when the name is an alias',
    other Map(LowCardinality(String), Array(String)) COMMENT 'Records of any further type in the same answer; empty in practice',
    INDEX values_bloom values TYPE bloom_filter(0.01) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (domain, hostname, type)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200
COMMENT 'MerkleMap DNS records database (2024-10-22). CC BY-NC-SA 4.0 - non-commercial, share-alike, credit MerkleMap. See LICENSE-merklemap.md';
