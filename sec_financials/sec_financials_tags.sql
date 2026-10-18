-- What each XBRL tag means.
--
-- The standard US-GAAP taxonomy plus every custom tag any filer has invented, which is most of
-- the 86,530 rows in a single quarter. `custom` is the flag that separates them, and it matters:
-- a custom tag is one company's private vocabulary and is not comparable to anything.
--
--     SELECT tlabel, doc FROM datasets.sec_financials_tags
--     WHERE tag = 'NetIncomeLoss' AND NOT custom LIMIT 1
--
-- `iord` says whether the element is an Instant or a Duration, which must agree with the `qtrs`
-- of the facts using it: an instant tag with qtrs > 0 would be a filer error. `crdr` is the
-- natural balance, debit or credit, which is how you know whether a positive number means an
-- increase or a decrease for that line.
ATTACH TABLE datasets.sec_financials_tags UUID 'dfe4578d-91f3-5afe-a589-864b63088b51'
(
    tag String,
    version LowCardinality(String),             -- taxonomy, or the filer's accession for custom
    custom Bool,                                -- invented by the filer; not comparable
    abstract Bool,                              -- a heading, carries no value
    datatype LowCardinality(String),
    iord LowCardinality(String),                -- 'I' instant or 'D' duration
    crdr LowCardinality(String),                -- 'C' credit or 'D' debit
    tlabel String,
    doc String
)
ENGINE = ReplacingMergeTree
-- No PARTITION BY. A tag is redefined identically in every quarter it appears, so the table is
-- deduplicated on (tag, version) rather than accumulating 69 copies of us-gaap.
ORDER BY (tag, version)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
