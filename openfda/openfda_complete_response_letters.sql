-- openFDA transparency/crl: letters in which FDA declined to approve a drug application as submitted, in full.
ATTACH TABLE datasets.openfda_complete_response_letters UUID '45363e2d-0a41-59fb-bf8a-a00a98290d12'
(
    file_name String COMMENT 'The name of the file',
    letter_date Nullable(Date32) COMMENT 'The date the letter was signed',
    approver_title LowCardinality(String),
    letter_year Nullable(UInt32),
    approval_status LowCardinality(String),
    approver_name LowCardinality(String),
    approver_center Array(LowCardinality(String)),
    company_rep String COMMENT 'The representative of the company',
    company_address String COMMENT 'The contact address of the company',
    company_name String COMMENT 'The name of the company',
    text String COMMENT 'The text of the file',
    application_number Array(String) COMMENT 'This corresponds to the NDA, ANDA, or BLA number reported by the labeler for products which have the corresponding Marketing Category designated',
    letter_type LowCardinality(String) COMMENT 'They type of letter'
)
ENGINE = MergeTree
ORDER BY file_name
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
