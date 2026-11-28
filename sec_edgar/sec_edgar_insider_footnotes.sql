-- The footnotes of Forms 3, 4 and 5. Every *_fn column of the transaction and holding tables
-- names footnotes by id (F1, F2, ...; comma-separated when several apply), and this is where
-- their text is: 10b5-1 trading plans, weighted average prices, which trust holds what.
--
-- SEC EDGAR, public domain (work of the US government).
ATTACH TABLE datasets.sec_edgar_insider_footnotes UUID '86ba6845-0022-564a-bf8f-b99f0151765b'
(
    unit LowCardinality(String) COMMENT 'The quarterly zip this row came from, as the SEC names it: ''2026q1'' for 2026q1_form345.zip',
    accession_number String COMMENT 'The EDGAR accession number, 0001234567-26-000123: the filer agent''s CIK, the year, a sequence. Joins every table of the filing and sec_edgar_filings',
    footnote_id String,
    footnote_text String
)
ENGINE = MergeTree
ORDER BY (accession_number, footnote_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
