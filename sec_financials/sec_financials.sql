-- Every number in every US public company's financial statements, since 2009.
--
-- The SEC derives these from the XBRL that 10-K and 10-Q filers are required to tag, and
-- publishes them quarterly as flat files. It is the open substitute for Compustat: ~220 million
-- facts, every filer, no licence, no vendor. One row is one tagged number from one filing.
--
--     -- Apple's revenue, as reported, by fiscal period.
--     SELECT n.ddate, n.qtrs, n.value / 1e9 AS billion_usd
--     FROM datasets.sec_financials AS n
--     INNER JOIN datasets.sec_financials_submissions AS s USING (adsh)
--     WHERE s.cik = 320193 AND n.tag = 'RevenueFromContractWithCustomerExcludingAssessedTax'
--       AND n.qtrs = 4 AND n.segments = '' AND n.coreg = ''
--     ORDER BY n.ddate
--
-- More than half the rows are breakdowns, not totals. `segments` carries the dimensional
-- qualifier a filer attached to a number - this revenue is the Americas, this one is iPhone, this
-- one is the pension plan's level-3 assets - and 1.9 million of 2024Q1's 3.4 million rows have
-- one. `coreg` does the same for a co-registrant subsidiary filing inside the parent's document.
-- A query that sums a tag without excluding them adds the parts to the whole and gets roughly
-- double, which is this dataset's version of the mistake lodes_od and world_bank_wdi each have
-- their own flavour of. THE CONSOLIDATED FIGURE IS segments = '' AND coreg = ''. Every query in
-- queries/ says so explicitly, and the monitor asserts both kinds are present so that a future
-- release which stops populating them cannot pass unnoticed.
--
-- qtrs IS THE DURATION, AND IT IS WHAT SEPARATES A BALANCE SHEET FROM AN INCOME STATEMENT.
-- 0 means a point in time (assets, cash, shares outstanding - measured at ddate); 1 means the
-- quarter ending at ddate; 4 means the year ending at ddate. Mixing them sums a company's annual
-- revenue to its quarterly revenue. In 2024Q1 the split is 1.5 million point-in-time, 1.5
-- million annual, 237k quarterly, and a long tail of 2, 3 and 5-to-8 quarter spans from
-- transition periods and odd fiscal years.
--
-- `value` IS NULLABLE AND ABOUT 3.6% OF IT IS NULL. A filer can tag a fact as present but
-- withheld, or the number can be genuinely non-numeric. Null, not zero: a missing liability is
-- not a liability of nothing.
ATTACH TABLE datasets.sec_financials UUID '55416d19-bd4c-5e39-9f09-8b0ebf52bdae'
(
    -- The accession number of the filing this came from, '0001477932-24-000711'. Joins
    -- sec_financials_submissions, which is where the company, the form type and the dates live.
    adsh String,
    tag String,                                 -- the XBRL element, 'Assets', 'NetIncomeLoss'
    -- Which taxonomy the tag is from: 'us-gaap/2023', or the filer's own accession number for a
    -- custom tag they invented. Joins sec_financials_tags on (tag, version).
    version LowCardinality(String),
    -- The period end the number refers to. Date32 rather than Date because filers typo the
    -- year and the SEC passes it through: 22010331 for 20130331, 29120531, and a handful of
    -- pre-1970 dates. Date tops out at 2149-06-06 and bottoms at 1970-01-01 and `toDateOrNull`
    -- saturates silently rather than refusing - the `OrNull` means "null if it is not a date",
    -- not "null if it is out of range" - so 145 facts used to read as 2149-06-06, which looks
    -- like data. They now read as what the filer actually wrote, which is visibly wrong.
    ddate Date32,
    -- 0 = instant, 1 = one quarter, 4 = one year, and so on. See above; this is not optional.
    --
    -- UInt16 rather than UInt8 for the same reason ddate is Date32. The SEC derives qtrs from
    -- the period the filer declared, so a typo'd year comes back as a duration: filing
    -- 0001511164-18-000281 has ddate 22011231 and qtrs 740, which is 185 years of accounting.
    qtrs UInt16,
    uom LowCardinality(String),                 -- 'USD', 'shares', 'USD/shares', 'pure'
    -- The dimensional qualifier, empty for the consolidated figure. See above.
    segments String,
    coreg LowCardinality(String),               -- co-registrant, empty for the parent
    value Nullable(Float64),                    -- NULL where the filer tagged no number
    footnote String
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
-- Tag first: "this measure, across companies and time" is the question this table is published to
-- answer, and one tag is a tiny slice of 220 million rows. ddate next so a period range prunes
-- within it, then the filing.
ORDER BY (tag, ddate, adsh, qtrs, segments, coreg)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
