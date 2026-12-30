-- openFDA drug/shortages: drugs in shortage, resolved shortages and discontinuations, one row per package.
ATTACH TABLE datasets.openfda_drug_shortages UUID '74c456fd-05d1-5063-bc13-c80cc1d0692c'
(
    generic_name LowCardinality(String) COMMENT 'Generic name(s) of the drug product',
    package_ndc String COMMENT 'This number, known as the NDC, identifies the labeler, product, and trade package size',
    discontinued_date Nullable(Date32) COMMENT 'Date the presentation was discontinued',
    update_type LowCardinality(String) COMMENT 'Type of update',
    initial_posting_date Nullable(Date32) COMMENT 'Date the presentation was added to the public website',
    contact_info LowCardinality(String) COMMENT 'Contact information',
    related_info LowCardinality(String) COMMENT 'Specific availability information for the presentation',
    openfda Tuple(
        application_number Array(String),
        brand_name Array(LowCardinality(String)),
        generic_name Array(LowCardinality(String)),
        manufacturer_name Array(LowCardinality(String)),
        product_ndc Array(String),
        product_type Array(LowCardinality(String)),
        route Array(LowCardinality(String)),
        substance_name Array(LowCardinality(String)),
        rxcui Array(String),
        spl_id Array(String),
        spl_set_id Array(String),
        package_ndc Array(String),
        unii Array(LowCardinality(String)),
        nui Array(LowCardinality(String)),
        pharm_class_pe Array(LowCardinality(String)),
        pharm_class_epc Array(LowCardinality(String)),
        pharm_class_cs Array(LowCardinality(String)),
        pharm_class_moa Array(LowCardinality(String))),
    update_date Nullable(Date32) COMMENT 'Date of update for the presentation',
    therapeutic_category Array(LowCardinality(String)),
    dosage_form LowCardinality(String) COMMENT 'The drug’s dosage form',
    presentation String COMMENT 'Drug name, form, strength, and NDC number',
    company_name LowCardinality(String) COMMENT 'Company name that makes this drug product',
    status LowCardinality(String) COMMENT 'Presentation shortage status',
    availability LowCardinality(String) COMMENT 'Availability Information',
    shortage_reason LowCardinality(String) COMMENT 'Reason for shortage of the presentation',
    change_date Nullable(Date32) COMMENT 'Date of update for the presentation',
    resolved_note LowCardinality(String) COMMENT 'Information related to the resolved status of the presentation',
    related_info_link LowCardinality(String) COMMENT 'FDA resources and links'
)
ENGINE = MergeTree
ORDER BY (generic_name, package_ndc)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
