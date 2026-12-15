-- Country names as Fastly writes them, capitalised, and their ISO 3166-1 alpha-2 codes: the table
-- ClickGems maps client_country through. Copied from its `rubygems.countries`.
ATTACH TABLE datasets.clickgems_countries UUID '3d9e3dc5-7b4d-56c8-a088-3d5686623dd5'
(
    name String,
    code LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY code
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
