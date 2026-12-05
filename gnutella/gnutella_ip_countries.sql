-- The country of each pseudonymised IP address in the traces (country.csv.gz of the source): the
-- authors looked the real address up in MaxMind GeoLite Country (August 2006) before mapping it.
ATTACH TABLE datasets.gnutella_ip_countries UUID 'ac4dfbd1-cd3a-5cf7-89bd-3e4d5bc605ee'
(
    ip IPv4 COMMENT 'as it appears in gnutella_events.ip and .con',
    country LowCardinality(String) COMMENT 'ISO 3166 code, or a GeoLite pseudo-code (EU, AP, A1, ...); empty when unknown'
)
ENGINE = MergeTree
ORDER BY ip
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
