-- Secondary practice locations (the Practice Location Reference File): every place an NPI
-- practises other than the primary location in nppes_providers.
--
-- CMS NPPES Data Dissemination. Public domain (US government work, CMS-6060-N).
ATTACH TABLE datasets.nppes_practice_locations UUID '339e7df6-de21-50c3-ae09-e64523aadea6'
(
    npi UInt64,
    address_1 String,
    address_2 String,
    city String,
    state LowCardinality(String),
    postal_code String,
    country LowCardinality(String),
    phone String,
    phone_extension String,
    fax String,
    source_file LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (npi, state, city)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
