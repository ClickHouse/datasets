-- Every filing of every filer with what the quarterly index leaves out: the second EDGAR accepted
-- it, the period it reports on, the 8-K item numbers, the primary document and its description,
-- the size, the file and film numbers, and whether it carries XBRL.
--
-- From the same nightly submissions.zip as sec_edgar_companies: for each CIK its newest filings
-- and, for an active filer, overflow files with the older ones, all read. It lists 27.46 M
-- (CIK, filing) pairs, the same filings as sec_edgar_filings less the second form type of the
-- 1,532 that have two. Rebuilt with the company register.
--
-- items is the reason to come here for an 8-K: 2.02 results of operations, 5.02 a director or
-- officer leaving or arriving, 1.01 a material agreement, 8.01 other events, 9.01 exhibits.
--
--     SELECT acceptance_time, items, primary_document FROM sec_edgar_filing_details
--     WHERE cik = 320193 AND form = '8-K' ORDER BY acceptance_time DESC LIMIT 10
--
-- The primary document is at https://www.sec.gov/Archives/edgar/data/<cik>/<accession_number
-- without dashes>/<primary_document>.
--
-- SEC EDGAR, public domain (work of the US government).
ATTACH TABLE datasets.sec_edgar_filing_details UUID 'e6e77c15-c131-5025-8956-167ee6f07fcb'
(
    cik UInt32 COMMENT 'The CIK whose filing list this came from; a joint filing appears under each of its filers',
    accession_number String COMMENT 'Joins sec_edgar_filings and every data-set table',
    filing_date Nullable(Date32),
    report_date Nullable(Date32) COMMENT 'The period or event the filing reports on, where it has one',
    acceptance_time Nullable(DateTime64(0, 'UTC')) COMMENT 'When EDGAR accepted the submission, in UTC: the filing index page shows the same instant in US Eastern time (18:06:41Z is 13:06:41 EST)',
    act LowCardinality(String) COMMENT 'The act the filing is made under: 33 (Securities Act), 34 (Exchange Act), 40 (Investment Company Act), ...',
    form LowCardinality(String),
    core_type LowCardinality(String) COMMENT 'The form type of the primary document, which for a few filings differs from form',
    file_number String COMMENT 'SEC file number: 001- for exchange-listed registrations, 333- for securities offerings, 021- for Form D, ...',
    film_number String,
    items Array(LowCardinality(String)) COMMENT 'Item numbers of an 8-K (and some other current reports): 2.02, 5.02, 9.01, ...',
    size UInt64 COMMENT 'Bytes of the complete submission',
    is_xbrl Bool,
    is_inline_xbrl Bool,
    primary_document String COMMENT 'File name of the main document inside the filing',
    primary_doc_description String
)
ENGINE = MergeTree
ORDER BY (cik, accession_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
