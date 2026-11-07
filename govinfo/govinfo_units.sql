-- The loader's ledger for the collections beyond BILLSTATUS: one row a unit of work, written
-- once its rows are in. A unit is a (congress, session, bill type) zip of BILLS, a month of
-- the Federal Register, a Statutes at Large volume, or a congress of PLAW.
--
-- BILLSTATUS has its own ledger in `govinfo_files`, because it is keyed on the congress and
-- the bill type and is rebuilt daily rather than resumed.
ATTACH TABLE datasets.govinfo_units UUID '4089d698-cbe4-5aba-8c6c-510cfe025803'
(
    collection LowCardinality(String) COMMENT 'BILLS, FR, STATUTE, PLAW',
    unit String COMMENT 'What identifies it within the collection: 119-1-hr, 2025-01, 138, 119',
    rows UInt32,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (collection, unit)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
