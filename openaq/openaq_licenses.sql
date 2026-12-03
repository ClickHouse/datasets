-- The licenses OpenAQ records for its data providers, with the permissions each grants, from
-- api.openaq.org/v3/licenses. Which of them a location is under is openaq_locations.license_ids.
ATTACH TABLE datasets.openaq_licenses UUID 'a54e2cb8-106e-5ea0-8c32-21cab9780fa3'
(
    id UInt32,
    name String,
    commercial_use_allowed Bool,
    attribution_required Bool,
    share_alike_required Bool,
    modification_allowed Bool,
    redistribution_allowed Bool,
    source_url String
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
