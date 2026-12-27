-- openFDA tobacco/problem: one row per report of a problem with a tobacco product.
ATTACH TABLE datasets.openfda_tobacco_problems UUID '40458a5f-8831-5767-a609-1ad3c81cbbba'
(
    report_id Int32 COMMENT '7-digit Individual Case Safety Record (ICSR) number (no spaces)',
    date_submitted Nullable(Date32) COMMENT 'Date report was received by CTP; this is the earliest date of report receipt, either to Safety Reporting Portal (SRP) or by other means',
    nonuser_affected LowCardinality(String) COMMENT 'Displays text reflecting the response to this optional question (2017 - 12/14/2018) or required question (12/15/2018 onward) as “No information provided” if not answered, or Yes/No',
    reported_health_problems Array(String),
    number_tobacco_products Int32 COMMENT 'System-calculated number of Tobacco Product Problems reported, displayed as a whole number, ≥ 0',
    number_health_problems Int32 COMMENT 'System-calculated number of Health Problems (i.e., MedDRA terms selected from a standardized list of symptoms, signs, diagnoses and outcomes) reported, displayed as a whole number, ≥0',
    reported_product_problems Array(LowCardinality(String)),
    tobacco_products Array(LowCardinality(String)),
    number_product_problems Int32 COMMENT 'System-calculated number of categorical Product Problems reported, displayed as a whole number, ≥0'
)
ENGINE = MergeTree
ORDER BY report_id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
