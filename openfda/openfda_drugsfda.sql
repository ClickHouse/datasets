-- openFDA drug/drugsfda: Drugs@FDA, one row per drug application since 1939, with its products and every submission.
ATTACH TABLE datasets.openfda_drugsfda UUID '236ac9b3-f371-5347-be81-2ac40b35b8c8'
(
    application_number String COMMENT 'This corresponds to the NDA, ANDA, or BLA number reported by the labeler for products which have the corresponding Marketing Category designated',
    submissions Array(Tuple(
        submission_type LowCardinality(String),
        submission_number LowCardinality(String),
        submission_status LowCardinality(String),
        submission_status_date Nullable(Date32),
        submission_class_code LowCardinality(String),
        submission_class_code_description LowCardinality(String),
        review_priority LowCardinality(String),
        application_docs Array(Tuple(
            id String,
            url LowCardinality(String),
            date Nullable(Date32),
            `type` LowCardinality(String),
            title LowCardinality(String))),
        submission_property_type Array(Tuple(
            code LowCardinality(String))),
        submission_public_notes LowCardinality(String))) COMMENT 'Submissions are used to group supporting documents relative to an application',
    sponsor_name LowCardinality(String) COMMENT 'The company that submitted an application to FDA for approval to market the drug product in the United States',
    openfda Tuple(
        application_number Array(String),
        brand_name Array(String),
        generic_name Array(String),
        manufacturer_name Array(String),
        product_ndc Array(String),
        product_type Array(LowCardinality(String)),
        route Array(LowCardinality(String)),
        substance_name Array(String),
        rxcui Array(String),
        spl_id Array(String),
        spl_set_id Array(String),
        package_ndc Array(String),
        unii Array(String),
        nui Array(LowCardinality(String)),
        pharm_class_epc Array(LowCardinality(String)),
        pharm_class_cs Array(LowCardinality(String)),
        pharm_class_moa Array(LowCardinality(String)),
        pharm_class_pe Array(LowCardinality(String))),
    products Array(Tuple(
        product_number LowCardinality(String),
        reference_drug LowCardinality(String),
        brand_name String,
        active_ingredients Array(Tuple(
            name LowCardinality(String),
            strength LowCardinality(String))),
        reference_standard LowCardinality(String),
        dosage_form LowCardinality(String),
        route LowCardinality(String),
        marketing_status LowCardinality(String),
        te_code LowCardinality(String))) COMMENT 'Information about the drug products'
)
ENGINE = MergeTree
ORDER BY application_number
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
