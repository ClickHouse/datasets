-- Holders of and applicants for Dealer's Aircraft Registration Certificates (DEALER): aircraft
-- dealers and manufacturers, who may fly aircraft they hold for sale under a dealer certificate
-- rather than registering each one. Expired certificates stay in the file for ninety days.
--
-- FAA Aircraft Registry, Releasable Aircraft Database. Public domain (work of the US government).
ATTACH TABLE datasets.faa_dealers UUID '930b1eab-b961-5a87-8f71-b7c335413994'
(
    certificate_number String COMMENT 'YY-NNNN',
    ownership LowCardinality(String) COMMENT 'Individual, Partnership, Corporation, Co-Owned, LLC, Non-Citizen Corporation',
    certificate_date Nullable(Date32),
    expiration_date Nullable(Date32),
    expired Bool,
    issue_count Nullable(UInt16) COMMENT 'Certificates issued under this number so far',
    name String,
    street String,
    street2 String,
    city String,
    state LowCardinality(String) COMMENT 'State, or a foreign country',
    zip_code String,
    other_names Array(String) COMMENT 'Co-owners or partners, up to twenty-five'
)
ENGINE = MergeTree
ORDER BY certificate_number
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
