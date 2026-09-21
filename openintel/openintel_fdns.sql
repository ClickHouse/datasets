-- Every DNS response OpenINTEL publishes openly: one row per resource record returned, across every
-- zone and every top list they measure, once a day since 2016. About a trillion rows.
--
-- The schema is OpenINTEL's own - one very wide, very sparse row that can carry any record type -
-- with four columns in front naming which measurement the row came from. It has grown over the
-- years, from 70 columns in the early Alexa runs to 100 now; a column a file predates is read as
-- empty rather than as an error, which is also how the source's nulls arrive here. Absent means the
-- empty string or zero, so queries do not need ifNull() everywhere.
ATTACH TABLE datasets.openintel_fdns UUID '04d78a08-a5b1-5043-9a77-6fc1060cc64b'
(
    basis LowCardinality(String),           -- 'zonefile' (a TLD zone) or 'toplist' (a ranked list)
    source LowCardinality(String),          -- 'se', 'fr', 'ch', 'tranco', 'umbrella', 'crux', ...
    list_country LowCardinality(String),    -- which country's CrUX list; empty for every other source
    date Date,                              -- the day of the measurement, from the object's path
    query_name String,                  -- the name asked about - the domain under measurement
    query_type LowCardinality(String),  -- the record type asked for
    response_type LowCardinality(String), -- the record type that came back, which is not always the one asked for
    response_name String,               -- the owner name of the record returned
    response_ttl Int32,                 -- TTL of that record, in seconds
    timestamp DateTime64(3),            -- when the query was made; the source stores epoch milliseconds
    rtt Float64,                        -- round trip time of the query, in seconds
    worker_id Int32,                    -- which measurement worker ran the query
    status_code Int32,                  -- DNS RCODE: 0 NOERROR, 2 SERVFAIL, 3 NXDOMAIN, ...
    ad_flag Int32,                      -- the resolver set the Authenticated Data bit - the answer validated under DNSSEC
    extended_error LowCardinality(String),
    section LowCardinality(String),     -- which section of the response the row came from: 'ans', 'aut', 'add'
    ip4_address String,                 -- the A record
    ip6_address String,                 -- the AAAA record
    country LowCardinality(String),     -- where the responding address geolocates - not where the domain is
    as LowCardinality(String),          -- the autonomous system announcing that address
    as_full LowCardinality(String),     -- and its name
    ip_prefix String,                   -- the BGP prefix the address falls in
    cname_name String,                  -- the CNAME target
    dname_name String,
    mx_address String,                  -- the MX target
    mx_preference Int32,
    ns_address String,                  -- the NS target
    txt_text String,                    -- the TXT record, one row per string
    ds_key_tag Int32,
    ds_algorithm Int32,
    ds_digest_type Int32,
    ds_digest String,
    dnskey_flags Int32,
    dnskey_protocol Int32,
    dnskey_algorithm Int32,
    dnskey_pk_rsa_n String,
    dnskey_pk_rsa_e String,
    dnskey_pk_rsa_bitsize Int32,
    dnskey_pk_eccgost_x String,
    dnskey_pk_eccgost_y String,
    dnskey_pk_dsa_t String,
    dnskey_pk_dsa_q String,
    dnskey_pk_dsa_p String,
    dnskey_pk_dsa_g String,
    dnskey_pk_dsa_y String,
    dnskey_pk_eddsa_a String,
    dnskey_pk_wire String,
    nsec_next_domain_name String,
    nsec_owner_rrset_types String,
    nsec3_hash_algorithm Int32,
    nsec3_flags Int32,
    nsec3_iterations Int32,
    nsec3_salt String,
    nsec3_next_domain_name_hash String,
    nsec3_owner_rrset_types String,
    nsec3param_hash_algorithm Int32,
    nsec3param_flags Int32,
    nsec3param_iterations Int32,
    nsec3param_salt String,
    spf_text String,
    soa_mname String,
    soa_rname String,
    soa_serial Int64,
    soa_refresh Int64,
    soa_retry Int64,
    soa_expire Int64,
    soa_minimum Int64,
    rrsig_type_covered LowCardinality(String),
    rrsig_algorithm Int32,
    rrsig_labels Int32,
    rrsig_original_ttl Int64,
    rrsig_signature_inception Int64,
    rrsig_signature_expiration Int64,
    rrsig_key_tag Int32,
    rrsig_signer_name String,
    rrsig_signature String,
    cds_key_tag Int32,
    cds_algorithm Int32,
    cds_digest_type Int32,
    cds_digest String,
    cdnskey_flags Int32,
    cdnskey_protocol Int32,
    cdnskey_algorithm Int32,
    cdnskey_pk_rsa_n String,
    cdnskey_pk_rsa_e String,
    cdnskey_pk_rsa_bitsize Int32,
    cdnskey_pk_eccgost_x String,
    cdnskey_pk_eccgost_y String,
    cdnskey_pk_dsa_t String,
    cdnskey_pk_dsa_q String,
    cdnskey_pk_dsa_p String,
    cdnskey_pk_dsa_g String,
    cdnskey_pk_dsa_y String,
    cdnskey_pk_eddsa_a String,
    cdnskey_pk_wire String,
    caa_flags Int32,
    caa_tag LowCardinality(String),
    caa_value String,
    tlsa_usage Int32,
    tlsa_selector Int32,
    tlsa_matchtype Int32,
    tlsa_certdata String,
    ptr_name String,                    -- the PTR target
    rank String                         -- the domain's position in the list, for the top-list measurements
)
ENGINE = MergeTree
-- No PARTITION BY. A partition per measurement-month is two thousand of them, and because parts
-- never merge across a partition boundary it had already produced 30,000 parts for the first 1% of
-- the data - on a disk that manages five to ten object operations a second. `source` leads the sort
-- key instead, so asking for one measurement still reads one range of the table rather than all of
-- it, and a day inside a domain's history is a handful of rows once the name is found.
ORDER BY (source, query_name, query_type, response_type, timestamp)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 3600;
