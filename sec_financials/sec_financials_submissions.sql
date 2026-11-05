-- One row per filing: who filed, what form, for which period.
--
-- Every number in sec_financials points here through `adsh`, and this is where the company is.
-- There is no company dimension in the SEC's publication - the name and the SIC code are
-- attributes of each filing, so a company that renames itself or is reclassified appears both
-- ways across quarters. `cik` is the stable identifier.
--
--     SELECT DISTINCT cik, name, sic FROM datasets.sec_financials_submissions
--     WHERE name ILIKE '%tesla%'
--
-- The addresses are the company's, not a person's. The filers in this dataset are corporations
-- submitting 10-K, 10-Q and 20-F reports, and the business and mailing addresses are the
-- registered contact details the SEC publishes with every filing. There is nothing here about
-- individuals - the insider forms that name people (3, 4, 5) are a different publication and are
-- not loaded.
ATTACH TABLE datasets.sec_financials_submissions UUID '4a8bcccd-f3b7-5381-ad6a-930d7b90f0d1'
(
    adsh String,                                -- accession number; joins sec_financials
    cik UInt32,                                 -- the company's permanent SEC identifier
    name String,                                -- as given on this filing
    sic LowCardinality(String),                 -- industry code, as given on this filing
    countryba LowCardinality(String),           -- business address
    stprba LowCardinality(String),
    cityba String,
    zipba LowCardinality(String),
    bas1 String,
    bas2 String,
    baph String,                                -- the company switchboard
    countryma LowCardinality(String),           -- mailing address
    stprma LowCardinality(String),
    cityma String,
    zipma LowCardinality(String),
    mas1 String,
    mas2 String,
    countryinc LowCardinality(String),          -- country of incorporation
    stprinc LowCardinality(String),             -- state of incorporation: Delaware, mostly
    ein String,
    former String,                              -- the previous name, when it changed
    changed String,
    afs LowCardinality(String),                 -- filer status: large accelerated, accelerated...
    wksi Bool,                                  -- well-known seasoned issuer
    fye LowCardinality(String),                 -- fiscal year end, MMDD
    form LowCardinality(String),                -- '10-K', '10-Q', '20-F', ...
    period Date32,                              -- balance sheet date; see ddate in sec_financials.sql
    fy UInt16,                                  -- fiscal year the filing is for; 0 if absent
    fp LowCardinality(String),                  -- 'FY', 'Q1'..'Q4'
    filed Date32,
    accepted DateTime,
    prevrpt Bool,                               -- this filing was later amended
    detail Bool,                                -- contains quantitative disclosures
    instance String,
    nciks UInt16,                               -- how many registrants are in this filing
    aciks String
)
ENGINE = MergeTree
-- No PARTITION BY. ~1 million rows over the whole archive.
-- cik first because "this company, over time" is the question; adsh completes the key.
ORDER BY (cik, period, adsh)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
