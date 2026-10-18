-- Where each number appeared in the filed statements.
--
-- A fact in sec_financials knows its tag and value but not whether the filer put it on the
-- balance sheet, the income statement or in a footnote. This table does: one row per
-- (filing, statement, line), with the label the filer printed next to it.
--
--     -- Reconstruct a company's income statement in the order it was presented.
--     SELECT p.line, p.plabel, n.value
--     FROM datasets.sec_financials_presentation AS p
--     INNER JOIN datasets.sec_financials AS n USING (adsh, tag, version)
--     WHERE p.adsh = '0000320193-23-000106' AND p.stmt = 'IS' AND n.qtrs = 4
--     ORDER BY p.line
--
-- `stmt` is BS, IS, CF, EQ, CI, UN or CP - balance sheet, income, cash flow, equity,
-- comprehensive income, unclassifiable, cover page. `negating` means the filer displayed the
-- value with its sign flipped, which is a presentation choice and not a property of the number:
-- the value in sec_financials is the real one.
ATTACH TABLE datasets.sec_financials_presentation UUID '8fbb63db-0f4e-58b6-a319-8c75ae7cb35b'
(
    adsh String,
    report UInt16,                              -- which rendered report within the filing
    line UInt16,                                -- order within that report
    stmt LowCardinality(String),                -- BS, IS, CF, EQ, CI, UN, CP
    inpth Bool,                                 -- presented parenthetically
    rfile LowCardinality(String),               -- 'H' htm or 'X' xml
    tag String,
    version LowCardinality(String),
    plabel String,                              -- the label as the filer printed it
    negating Bool
)
ENGINE = MergeTree
-- No PARTITION BY. ~50 million rows.
ORDER BY (adsh, report, line)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
