-- The reporting persons of each Form 3, 4 and 5: one row per person per filing. A filing by a
-- group (a fund and its general partner, say) has several.
--
-- These are individuals' and entities' names and the business addresses they gave on a public
-- filing; the SEC publishes them on every form.
--
-- SEC EDGAR, public domain (work of the US government).
ATTACH TABLE datasets.sec_edgar_insider_owners UUID 'fbd50a1a-7fed-50fd-8eb1-2f8cff5f06a7'
(
    unit LowCardinality(String) COMMENT 'The quarterly zip this row came from, as the SEC names it: ''2026q1'' for 2026q1_form345.zip',
    accession_number String COMMENT 'The EDGAR accession number, 0001234567-26-000123: the filer agent''s CIK, the year, a sequence. Joins every table of the filing and sec_edgar_filings',
    owner_cik UInt32 COMMENT 'The reporting person''s own CIK: insiders are filers too',
    owner_name String,
    relationship LowCardinality(String) COMMENT 'Director, Officer, TenPercentOwner, Other - comma-separated when several apply',
    title String,
    other_text String,
    street1 String,
    street2 String,
    city String,
    state LowCardinality(String),
    zipcode String,
    state_description LowCardinality(String),
    file_number String
)
ENGINE = MergeTree
ORDER BY (owner_cik, accession_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
