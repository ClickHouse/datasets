-- The loader's ledger: one row a TIGER/Line vintage, written once its areas are in.
ATTACH TABLE datasets.zcta_files UUID '29224c21-8c32-54ec-995c-9e4d01505a22'
(
    vintage UInt16,
    areas UInt32,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY vintage
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
