-- openFDA device/classification: one row per device product code, with its class, regulation and everything registered under it.
ATTACH TABLE datasets.openfda_device_classification UUID 'd7b73609-99ef-58ec-aed0-b2c23451908a'
(
    product_code String COMMENT 'A three-letter identifier assigned to a device category',
    third_party_flag LowCardinality(String) COMMENT 'Eligibility for a manufacturer to utilize a contracted Accredited Person in lieu of direct submission to FDA. By law, FDA must in turn issue a final determination within 30 days after receiving the recommendation of...',
    life_sustain_support_flag LowCardinality(String) COMMENT 'An indicator that the device is essential to, or yields information that is essential to, the restoration or continuation of a bodily function important to the continuation of human life',
    gmp_exempt_flag LowCardinality(String) COMMENT 'An indication the device is exempt from Good Manufacturing Processes CFR 820. U.S. zip code of the Applicant',
    summary_malfunction_reporting LowCardinality(String) COMMENT 'The Voluntary Malfunction Summary Reporting Program allows participating companies to submit certain medical device malfunction reports in summary form on a quarterly basis',
    openfda Tuple(
        pma_number Array(String),
        registration_number Array(String),
        fei_number Array(String),
        k_number Array(String)),
    review_panel LowCardinality(String) COMMENT 'Known as the “510(k) Review Panel” since 2014, this helps define the review division within CDRH in which the 510(k) would be reviewed, if it were reviewed today; this is derived from the procode and is always the...',
    medical_specialty LowCardinality(String) COMMENT 'Regulation Medical Specialty is assigned based on the regulation (e.g. 21 CFR Part 888 is Orthopedic Devices) which is why Class 3 devices lack the “Regulation Medical Specialty” field',
    device_name String COMMENT 'This is the proprietary name, or trade name, of the cleared device',
    review_code LowCardinality(String),
    unclassified_reason LowCardinality(String) COMMENT 'This indicates the reason why a device is unclassified (e.g. Pre-Amendment)',
    medical_specialty_description LowCardinality(String) COMMENT 'Same as above but with the codes replaced with a human readable description',
    device_class LowCardinality(String) COMMENT 'A risk based classification system for all medical devices ((Federal Food, Drug, and Cosmetic Act, section 513)',
    definition String COMMENT 'Compositional definition of a medical device, based on the input of nomenclature experts, incorporating the definition of components of a device',
    regulation_number String COMMENT 'The classification regulation in the Code of Federal Regulations (CFR) under which the device is identified, described, and formally classified (Code of Federal regulations Title 21, 862.00 through 892.00)',
    implant_flag LowCardinality(String) COMMENT 'An indicator that the device is placed into a surgically or naturally formed cavity of the human body',
    submission_type_id LowCardinality(String) COMMENT 'The submission type (510(k), PMA, 510(k) Exempt) to which a product code is limited, or “Contact ODE” if its limitations (if any) are undetermined'
)
ENGINE = MergeTree
ORDER BY product_code
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
