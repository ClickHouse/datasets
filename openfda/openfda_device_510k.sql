-- openFDA device/510k: one row per 510(k) premarket notification, the usual way a medical device gets to market.
ATTACH TABLE datasets.openfda_device_510k UUID '637bcb01-6a24-5d67-8c20-9de776af0dde'
(
    product_code LowCardinality(String) COMMENT 'A three-letter identifier assigned to a device category',
    k_number String COMMENT 'FDA-assigned premarket notification number, including leading letters',
    third_party_flag LowCardinality(String) COMMENT 'Eligibility for a manufacturer to utilize a contracted Accredited Person in lieu of direct submission to FDA yielding a streamlined review process',
    city String COMMENT 'City of the delivery address of the applicant',
    advisory_committee_description LowCardinality(String) COMMENT 'Full spelling of the Advisory Committee abbreviation (e.g. Gastroenterology and Urology Devices Panel of the Medical Devices Advisory Committee). (note that `&` and `and` have been removed from the descriptions as...',
    address_1 String COMMENT 'Delivery address of the applicant',
    address_2 LowCardinality(String) COMMENT 'Delivery address of the applicant',
    statement_or_summary LowCardinality(String) COMMENT 'A statement or summary can be provided per 21 CFR 807.3(n) and (o)',
    openfda Tuple(
        device_name LowCardinality(String),
        medical_specialty_description LowCardinality(String),
        regulation_number LowCardinality(String),
        device_class LowCardinality(String)),
    zip_code String COMMENT 'Portion of address that designates the U.S. zip code of applicant',
    applicant String COMMENT 'The manufacturer of record or third party who submits a 510(k) submission',
    decision_date Nullable(Date32) COMMENT 'This is the date on which FDA rendered a final decision on a 510(k) submission',
    decision_code LowCardinality(String) COMMENT 'Four letter codes that denote the specific substantial equivalence decision rendered by FDA on a specific 510(k)',
    country_code LowCardinality(String) COMMENT 'The numeric 2 character code (ISO 3166-1 alpha-2) that designates the country of a postal delivery location (also known as country code)',
    device_name String COMMENT 'This is the proprietary name of the cleared device (trade name)',
    advisory_committee LowCardinality(String) COMMENT 'Code under which the product was originally classified, based on the product code',
    contact String COMMENT 'Per 21 CFR 807.3(e), this is the official correspondent designated by the owner or operator of an establishment as responsible for the following: (1) The annual registration of the establishment and (2) Contact with...',
    expedited_review_flag LowCardinality(String) COMMENT 'Qualifying products are eligible for ‘priority review’ by CDRH in one of four possible review tracks if it is intended to treat or diagnose a life-threatening or irreversibly debilitating disease or condition and is:...',
    state LowCardinality(String) COMMENT 'This is the state of record of U.S. based applicants',
    date_received Nullable(Date32) COMMENT 'Date that the FDA Document Control Center received the submission',
    review_advisory_committee LowCardinality(String) COMMENT 'Known as the “510(k) Review Panel” since 2014, this helps define the review division within CDRH in which the 510(k) would be reviewed, if it were reviewed today; this is derived from the procode and is always the...',
    postal_code String COMMENT 'A series of letters and/or digits, sometimes including spaces or punctuation, included in a postal address for the purpose of sorting mail',
    decision_description LowCardinality(String) COMMENT 'This is the full spelling associated with the abbreviated decision code (e.g. Substantially Equivalent - Postmarket Surveillance Required)',
    clearance_type LowCardinality(String) COMMENT 'Denotes the submission method utilized for the submission of the 510(k)'
)
ENGINE = MergeTree
ORDER BY (product_code, k_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
