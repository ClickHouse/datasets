-- Every distinct machine-readable file we have fetched, with its header: one row per content
-- version, so a hospital that republishes adds a row and an unchanged file does not.
--
-- A file is identified by what is in it - the SHA-256 of the bytes downloaded - and, for a zip or
-- an Excel workbook, by which member or worksheet: file_id is derived from those two, and is the
-- key hospital_prices_charges rows carry. The URL is where we first fetched that content; the same
-- bytes at a second URL are not loaded twice.
--
-- Files that could not be read as one of the CMS templates are here too, with format
-- 'unsupported' and the reason in `error`, and no rows in the charges table - a pre-2024 layout of
-- the hospital's own, a PDF behind a .csv name, an HTML page where the file should be. That is the
-- part of the published data this collection does not have, listed rather than silently missing.
--
-- This is also the loader's ledger: a file whose row is here is not loaded again unless
-- parser_version has moved on. The row is written after the charges, and the charges insert has
-- a query id derived from file_id, so a load that died in between is undone (drop_parts_of) and
-- redone rather than doubled.
ATTACH TABLE datasets.hospital_prices_files UUID 'a4b94c26-bd11-57c6-b2b0-05bdeeda2832'
(
    file_id UInt64,
    sha256 FixedString(64) COMMENT 'Of the bytes downloaded (the zip, for a member of one)',
    member String COMMENT 'The path inside a zip, or the worksheet of an Excel workbook; empty for a plain file',
    url String COMMENT 'Where the content was first fetched',
    fetched_at DateTime COMMENT 'When it was first fetched',
    http_last_modified Nullable(DateTime) COMMENT 'The Last-Modified the server sent with it, if any',
    bytes UInt64 COMMENT 'Size of the download',
    format LowCardinality(String) COMMENT 'csv_tall, csv_wide, json, xlsx_tall, xlsx_wide; unsupported (not a CMS layout) or error (could not be read to the end)',
    version LowCardinality(String) COMMENT 'The template version the file declares: 2.0.0, 2.2.0, 3.0.0, ...',
    hospital_name String,
    last_updated_on Nullable(Date) COMMENT 'When the hospital says it updated the file',
    last_updated_on_raw String COMMENT 'The same, as written',
    location_names Array(String) COMMENT 'location_name (hospital_location in 2.x): every location the file covers',
    addresses Array(String),
    license_number String,
    license_state LowCardinality(String),
    type_2_npis Array(String) COMMENT 'The hospital''s organisational NPIs (3.0)',
    attestation String COMMENT 'The attestation (affirmation in 2.x) statement',
    confirm_attestation String COMMENT 'Its confirmation, as written: true, TRUE, ...',
    attester_name String,
    general_contract_provisions String,
    header_extra Map(String, String) COMMENT 'Header fields that are not CMS ones',
    rows UInt64 COMMENT 'Rows in hospital_prices_charges',
    items UInt64 COMMENT 'standard_charge_information items (JSON only)',
    payer_plans UInt32 COMMENT 'Distinct payer and plan pairs',
    error String COMMENT 'Why an unsupported or error file could not be read',
    parser_version UInt16,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY file_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
