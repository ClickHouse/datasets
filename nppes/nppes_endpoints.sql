-- Electronic endpoints (the Endpoint Reference File): the Direct messaging addresses, FHIR
-- servers and other addresses at which an NPI receives health information electronically, and
-- the organisation each is affiliated with.
--
-- CMS NPPES Data Dissemination. Public domain (US government work, CMS-6060-N).
ATTACH TABLE datasets.nppes_endpoints UUID '8f07173b-d531-5e7b-a932-694fb44e0e39'
(
    npi UInt64,
    endpoint_type LowCardinality(String) COMMENT 'DIRECT, FHIR, CONNECT, WEB, SOAP, OTHERS, ...',
    endpoint_type_description LowCardinality(String),
    endpoint String COMMENT 'The address: a Direct mailbox, a URL',
    affiliation Bool COMMENT 'Whether the endpoint belongs to an affiliated organisation rather than the NPI itself',
    endpoint_description String,
    affiliation_legal_business_name String,
    use_code LowCardinality(String),
    use_description LowCardinality(String),
    other_use_description String,
    content_type LowCardinality(String),
    content_description LowCardinality(String),
    other_content_description String,
    affiliation_address_1 String,
    affiliation_address_2 String,
    affiliation_city String,
    affiliation_state LowCardinality(String),
    affiliation_country LowCardinality(String),
    affiliation_postal_code String,
    source_file LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (npi, endpoint_type)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
