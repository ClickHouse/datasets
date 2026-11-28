-- Who owns whom: GLEIF's Level 2 relationship records. Each row says that the start LEI is
-- consolidated by the end LEI - its direct or its ultimate accounting parent - or is a branch of
-- it, or, for funds, is managed by, a sub-fund of, or a feeder into it.
--
--     SELECT r.relationship_type, p.legal_name
--     FROM datasets.gleif_relationships AS r JOIN datasets.gleif_lei AS p ON p.lei = r.end_lei
--     WHERE r.start_lei = '7LTWFZYICNSX8D621K86'
--
-- Parents are reported by the child, and only where it has an accounting parent that itself has
-- an LEI; the rest file a reporting exception (gleif_reporting_exceptions) saying why not.
--
-- GLEIF golden copy, CC0 1.0.
ATTACH TABLE datasets.gleif_relationships UUID 'ff1ebbab-78ac-5e07-98df-c1d759423613'
(
    start_lei String COMMENT 'The child: the entity the relationship is reported about',
    start_node_type LowCardinality(String) COMMENT 'Always LEI in the golden copy',
    end_lei String COMMENT 'The parent, head office, fund manager or umbrella fund',
    end_node_type LowCardinality(String),
    relationship_type LowCardinality(String) COMMENT 'IS_DIRECTLY_CONSOLIDATED_BY, IS_ULTIMATELY_CONSOLIDATED_BY, IS_INTERNATIONAL_BRANCH_OF, IS_FUND-MANAGED_BY, IS_SUBFUND_OF, IS_FEEDER_TO',
    relationship_status LowCardinality(String) COMMENT 'ACTIVE or INACTIVE',
    periods Array(Tuple(type String, start Nullable(DateTime64(3, 'UTC')), end Nullable(DateTime64(3, 'UTC')))) COMMENT 'RELATIONSHIP_PERIOD, ACCOUNTING_PERIOD, DOCUMENT_FILING_PERIOD',
    qualifiers Array(Tuple(dimension String, category String)) COMMENT 'e.g. ACCOUNTING_STANDARD: IFRS or US_GAAP',
    quantifiers Array(Tuple(method String, amount Nullable(Float64), units String)) COMMENT 'e.g. ACCOUNTING_CONSOLIDATION, 100, PERCENTAGE',
    initial_registration_date Nullable(DateTime64(3, 'UTC')),
    last_update_date Nullable(DateTime64(3, 'UTC')),
    registration_status LowCardinality(String) COMMENT 'PUBLISHED, LAPSED, RETIRED, ...',
    next_renewal_date Nullable(DateTime64(3, 'UTC')),
    managing_lou LowCardinality(String),
    validation_sources LowCardinality(String),
    validation_documents LowCardinality(String) COMMENT 'ACCOUNTS_FILING, REGULATORY_FILING, SUPPORTING_DOCUMENTS, ...',
    validation_reference String COMMENT 'Often the URL of the filing that shows the relationship',
    publish_date DateTime('UTC') COMMENT 'The golden copy this row came from'
)
ENGINE = MergeTree
ORDER BY (start_lei, relationship_type, end_lei)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
