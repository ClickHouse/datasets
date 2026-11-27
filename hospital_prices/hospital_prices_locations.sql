-- The hospitals' own directory of their files: every entry of every cms-hpt.txt we read, per run.
--
-- Since 2024 a hospital has to keep a plain text file called cms-hpt.txt at the root of the
-- website that hosts its machine-readable file (45 CFR 180.50(d)(6)), naming each location, the
-- page the file is linked from, the file's URL and a contact. CMS does not collect them; this
-- table is that collection, as of each run. A health system usually lists all its hospitals in
-- one cms-hpt.txt, so one domain gives many rows, and several locations often share one file.
--
-- contact_name and contact_email are the point of contact the rule requires the hospital to
-- publish for questions about the file, and are kept as published.
ATTACH TABLE datasets.hospital_prices_locations UUID 'c2739814-d7f5-50ad-83fe-502a2494232a'
(
    run_date Date,
    domain String COMMENT 'The host whose /cms-hpt.txt this came from, after redirects',
    location_name String,
    source_page_url String,
    mrf_url String COMMENT 'The machine-readable file; hospital_prices_fetches.url',
    contact_name String,
    contact_email String,
    entry UInt16 COMMENT 'Position in the cms-hpt.txt, from 1'
)
ENGINE = MergeTree
ORDER BY (run_date, domain, entry)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
