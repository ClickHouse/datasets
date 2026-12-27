-- openFDA other/nsde: NDC SPL data elements, one row per drug package, with marketing dates and billing units.
ATTACH TABLE datasets.openfda_drug_nsde UUID 'dc0f04a7-ac71-5b89-a49e-aa4e438d5d6c'
(
    package_ndc String,
    proprietary_name String,
    application_number_or_citation String,
    product_type LowCardinality(String),
    marketing_start_date Nullable(Date32),
    marketing_category LowCardinality(String),
    package_ndc11 String,
    dosage_form LowCardinality(String),
    marketing_end_date Nullable(Date32),
    billing_unit LowCardinality(String),
    inactivation_date Nullable(Date32) COMMENT 'The date on which registration or listing data was inactivated by FDA due to inaccuracies, incompleteness or incompliance',
    reactivation_date Nullable(Date32) COMMENT 'The date on which a previously FDA inactivated registration or listing data is reactivated'
)
ENGINE = MergeTree
ORDER BY package_ndc
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
