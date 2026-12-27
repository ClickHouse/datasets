-- openFDA drug/orangebook: the Orange Book of approved drugs with therapeutic equivalence, patents and exclusivity.
ATTACH TABLE datasets.openfda_drug_orange_book UUID 'edf999ab-0423-560c-89b3-3efb3ddf7c6e'
(
    approval_date Nullable(Date32) COMMENT 'The date the product was approved as stated in the FDA approval letter to the applicant',
    product_number LowCardinality(String) COMMENT 'The FDA assigned number to identify the application products',
    products Array(Tuple(
        active_ingredients Array(Tuple(
            name LowCardinality(String),
            strength LowCardinality(String))),
        brand_name String,
        application_name LowCardinality(String),
        application_type LowCardinality(String),
        application_number String,
        reference_listed_drug Bool,
        reference_standard Bool,
        marketing_status LowCardinality(String),
        application_full_name LowCardinality(String),
        dosage_form LowCardinality(String),
        route LowCardinality(String),
        therapeutic_equivalence_codes Array(LowCardinality(String)))),
    approved_prior_to_1982 Bool COMMENT 'Products approved prior to the January 1, 1982 contain the phrase: "Approved prior to Jan 1, 1982"',
    exclusivity Array(Tuple(
        exclusivity_code String,
        exclusivity_expiration_date Nullable(Date32))),
    patents Array(Tuple(
        patent_number String,
        expiration_date Nullable(Date32),
        patent_use_code String,
        patent_submission_date Nullable(Date32),
        drug_product_flag Bool,
        drug_substance_flag Bool,
        patent_delist_flag Bool))
)
ENGINE = MergeTree
ORDER BY tuple()
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
