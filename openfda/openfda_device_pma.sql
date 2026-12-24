-- openFDA device/pma: one row per premarket approval of a high-risk device, and per supplement to one.
ATTACH TABLE datasets.openfda_device_pma UUID 'd6fa2ca2-e8f0-5bae-86d6-8e4eb8930325'
(
    product_code LowCardinality(String) COMMENT 'A three-letter identifier assigned to a device category',
    pma_number LowCardinality(String) COMMENT 'FDA-assigned premarket application number, including leading letters',
    supplement_number LowCardinality(String) COMMENT 'FDA assigned supplement number',
    applicant LowCardinality(String) COMMENT 'The manufacturer of record or third party who submits a PMA submission for clearance (also known as sponsor)',
    street_1 LowCardinality(String) COMMENT 'Delivery address of the applicant',
    street_2 LowCardinality(String) COMMENT 'Delivery address of the applicant',
    city LowCardinality(String) COMMENT 'City of record of the applicant',
    state LowCardinality(String) COMMENT 'Portion of address that designates the state of the applicant',
    zip LowCardinality(String) COMMENT 'Portion of address that designates the zip code of the applicant',
    zip_ext LowCardinality(String) COMMENT 'Portion of address that designates the “speed zip” or the “+4” of the applicant',
    generic_name LowCardinality(String) COMMENT 'Common or generic name as specified in the submission',
    trade_name String COMMENT 'This is the proprietary name of the approved device',
    advisory_committee LowCardinality(String) COMMENT 'This equates to the review division within CDRH in which the PMA would be reviewed, if it were reviewed today; this is derived from the procode and is always same as the “Review Panel” field in the Device...',
    advisory_committee_description LowCardinality(String) COMMENT 'Full spelling of the Advisory committee abbreviation (e.g. gastroenterology)',
    supplement_type LowCardinality(String) COMMENT 'Link to general criteria used for PMA regulation',
    supplement_reason LowCardinality(String) COMMENT 'General description for the reason for the supplement or application',
    expedited_review_flag LowCardinality(String) COMMENT 'Flag indicating that the approval review process was expidited',
    date_received Nullable(Date32) COMMENT 'Date that the FDA Document Control Center received the submission',
    decision_date Nullable(Date32) COMMENT 'This is the date that FDA rendered a decision on the status of a PMA submission (i.e. clearance)',
    docket_number LowCardinality(String) COMMENT 'The assigned posted docket number in the Federal Register',
    decision_code LowCardinality(String) COMMENT 'A four digit code reflecting the final decision for a PMA submission',
    ao_statement String COMMENT 'Approval order statement: a brief description of the reason for the supplement/application approval by FDA',
    openfda Tuple(
        device_name LowCardinality(String),
        medical_specialty_description LowCardinality(String),
        regulation_number LowCardinality(String),
        device_class LowCardinality(String)),
    fed_reg_notice_date Nullable(Date32)
)
ENGINE = MergeTree
ORDER BY (product_code, pma_number, supplement_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
