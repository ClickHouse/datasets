-- Full text of every claim of every pre-grant publication. From one file per publication year.
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_claims UUID '77246305-3846-5d54-9b75-609c2fe2f53b'
(
    pgpub_id String COMMENT 'Pre-grant publication number, 11 digits: year and serial (20010000001)',
    claim_sequence UInt32,
    claim_text String,
    dependent String,
    claim_number String,
    file_year UInt16 COMMENT 'The year in the name of the source file this row came from'
)
ENGINE = MergeTree
ORDER BY (pgpub_id, claim_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Full text of every claim of every pre-grant publication. From one file per publication year. PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
