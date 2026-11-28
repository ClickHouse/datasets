-- Every filing EDGAR has disseminated since 1993: who filed, which form, on what day.
--
-- The SEC's quarterly full index (full-index/<year>/QTR<n>/master.idx), all 136 quarters of it,
-- rebuilt from scratch whenever a quarter's file changes - which for the current quarter is every
-- night. One row per filer per filing per form type: a filing made jointly by several companies
-- (a merger proxy, a tender offer by an acquirer for a target) appears once under each CIK, and
-- 1,532 filings that are two forms at once (an SC 13E3 that is also an SC TO-T) once under each.
--
-- The document itself is at
--     https://www.sec.gov/Archives/edgar/data/<cik>/<accession_number>.txt
-- and its index page at .../data/<cik>/<accession_number without dashes>/.
--
-- company is the name the SEC had for the filer when the filing was made; sec_edgar_companies
-- has the current one and every former one with dates.
--
-- SEC EDGAR, public domain (work of the US government).
ATTACH TABLE datasets.sec_edgar_filings UUID '3ea5edc6-2d66-590f-b95e-bee7740d6d20'
(
    cik UInt32 COMMENT 'Central Index Key of the filer, or of the subject company; joins sec_edgar_companies.cik',
    company String COMMENT 'The name on file for that CIK at the time of the filing',
    form LowCardinality(String) COMMENT 'Form type as EDGAR records it: 10-K, 8-K, 4, 13F-HR, D, SC 13D, ... (739 distinct)',
    date_filed Date32,
    accession_number String COMMENT 'The EDGAR accession number: the submitting agent''s CIK, the year, a sequence. Joins sec_edgar_filing_details and every data-set table',
    quarter LowCardinality(String) COMMENT 'The quarterly index file the row came from, 1993Q1 to the present'
)
ENGINE = MergeTree
ORDER BY (cik, date_filed, accession_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
