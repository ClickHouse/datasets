-- Who a CIK is. Every name the SEC has on file for every filer, past and present.
--
-- edgar_logs records a Central Index Key and nothing else - the access log carries no names -
-- and this is the table that turns one into the other. It covers 87.0% of the 701,256 CIKs
-- that appear in the log; the rest are filers the SEC has since removed from the lookup.
--
-- From https://www.sec.gov/Archives/edgar/cik-lookup-data.txt, which is a flat list of every
-- name any CIK has ever filed under. Works of the US government; public domain.
--
-- It is not one row a CIK. A company that changed its name, or that files under a trading
-- name as well as a legal one, has a row for each: 1,066,570 rows for 992,108 CIKs. There is
-- no date on them and no flag for which is current, so joining without an aggregate
-- multiplies rows. `any(name)` or `groupUniqArray(name)` is usually what is wanted.
ATTACH TABLE datasets.edgar_filers UUID '1898569a-eae6-5c37-90c6-a86cb99c36cb'
(
    cik UInt64 COMMENT 'Central Index Key; joins to edgar_logs.cik and sec_financials_submissions.cik',
    name String COMMENT 'One of the names this CIK has filed under, as the SEC spells it - upper case, with the punctuation of the legal name'
)
ENGINE = MergeTree
ORDER BY (cik, name)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
