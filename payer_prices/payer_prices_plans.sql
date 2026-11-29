-- The plans of every reporting structure in every insurer index: one row per plan per structure.
--
-- Join to payer_prices_toc on (source, edition, index_id, structure) for the files that price
-- the plan. A plan is identified by plan_id_type and plan_id - an EIN for an employer's group
-- plan, a HIOS id for a marketplace plan - and the same plan appears in many structures and many
-- months. plan_sponsor_name is the employer, where the insurer gives it.
ATTACH TABLE datasets.payer_prices_plans UUID 'b7b1447b-d126-5601-85ff-f73b171a9938'
(
    source LowCardinality(String),
    edition Date,
    index_id UInt64,
    structure UInt32,
    plan_name String,
    plan_id_type LowCardinality(String) COMMENT 'EIN or HIOS, as written (case varies)',
    plan_id String,
    plan_market_type LowCardinality(String) COMMENT 'group or individual',
    issuer_name String,
    plan_sponsor_name String,
    extra Map(String, String) COMMENT 'Keys of the plan object that are not in the schema'
)
ENGINE = MergeTree
ORDER BY (source, edition, index_id, structure)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
