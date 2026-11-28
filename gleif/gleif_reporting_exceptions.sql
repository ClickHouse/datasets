-- Why an entity reports no parent. An LEI holder must name its direct and ultimate accounting
-- parents, or say why it cannot: there is none (NATURAL_PERSONS, NON_CONSOLIDATING), the parent
-- has no LEI or will not consent, disclosure is against the law (LEGAL_OBSTACLES), or would harm
-- it (DETRIMENT_NOT_EXCLUDED). One row per LEI per exception category.
--
--     SELECT reasons[1] AS reason, count() FROM datasets.gleif_reporting_exceptions
--     WHERE category = 'ULTIMATE_ACCOUNTING_CONSOLIDATION_PARENT' GROUP BY reason ORDER BY 2 DESC
--
-- GLEIF golden copy, CC0 1.0.
ATTACH TABLE datasets.gleif_reporting_exceptions UUID '57e7b93f-f197-5180-a244-56a7503bf578'
(
    lei String,
    category LowCardinality(String) COMMENT 'DIRECT_ACCOUNTING_CONSOLIDATION_PARENT, ULTIMATE_ACCOUNTING_CONSOLIDATION_PARENT, or a fund category',
    reasons Array(LowCardinality(String)) COMMENT 'NATURAL_PERSONS, NON_CONSOLIDATING, NO_KNOWN_PERSON, NON_PUBLIC, LEGAL_OBSTACLES, CONSENT_NOT_OBTAINED, BINDING_LEGAL_COMMITMENTS, DETRIMENT_NOT_EXCLUDED, DISCLOSURE_DETRIMENTAL',
    references Array(String) COMMENT 'Free text, e.g. the name of a parent that has no LEI',
    publish_date DateTime('UTC') COMMENT 'The golden copy this row came from'
)
ENGINE = MergeTree
ORDER BY (lei, category)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
