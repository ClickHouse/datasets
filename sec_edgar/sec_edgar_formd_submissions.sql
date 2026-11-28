-- One row per Form D: the notice a company files within fifteen days of first selling securities
-- in an offering exempt from registration - private placements under Regulation D, venture
-- rounds, hedge and private equity funds raising capital. From 2008, when Form D moved onto EDGAR
-- (electronic filing became mandatory in March 2009).
--
-- SEC EDGAR, public domain (work of the US government).
ATTACH TABLE datasets.sec_edgar_formd_submissions UUID '75f140b8-0651-5152-9f23-850af0fdaf8b'
(
    unit LowCardinality(String) COMMENT 'The quarterly zip this row came from: ''2026q1'' for 2026q1_d.zip',
    accession_number String COMMENT 'The EDGAR accession number, 0001234567-26-000123: the filer agent''s CIK, the year, a sequence. Joins every table of the filing and sec_edgar_filings',
    file_num String,
    filing_date Date32 COMMENT 'When EDGAR accepted the filing',
    sic_code String,
    schema_version LowCardinality(String),
    submission_type LowCardinality(String) COMMENT '13F-HR holdings report, 13F-NT notice (holdings reported by another manager), and their /A amendments',
    test_or_live LowCardinality(String) COMMENT 'LIVE for real filings',
    over100_persons_flag Nullable(Bool),
    over100_issuer_flag Nullable(Bool)
)
ENGINE = MergeTree
ORDER BY (filing_date, accession_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
