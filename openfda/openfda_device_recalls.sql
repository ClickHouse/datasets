-- openFDA device/recall: one row per recalled device product, with the root cause FDA determined.
ATTACH TABLE datasets.openfda_device_recalls UUID '5d431fa6-ab99-556d-b2db-c8a273f29ef6'
(
    product_code LowCardinality(String) COMMENT 'A three-letter identifier assigned to a device category',
    product_res_number String,
    cfres_id String COMMENT 'cfRes internal recall identifier',
    event_date_initiated Nullable(Date32) COMMENT 'Date that the firm first began notifying the public or their consignees of the recall',
    event_date_posted Nullable(Date32) COMMENT 'Indicates the date FDA classified the recall, but it does not necessarily mean that the recall is new',
    recall_status LowCardinality(String) COMMENT 'Current status of the recall',
    res_event_number String COMMENT 'A five digit, numerical designation assigned by FDA to a specific recall event used for tracking purposes',
    k_numbers Array(String),
    product_description String COMMENT 'Brief description of the product being recalled',
    code_info String COMMENT 'A list of all lot and/or serial numbers, product numbers, packer or manufacturer numbers, sell or use by dates, etc., which appear on the product or its labeling',
    firm_fei_number LowCardinality(String) COMMENT 'Facility identifier assigned to facility by the FDA Office of Regulatory Affairs',
    recalling_firm LowCardinality(String) COMMENT 'The firm that initiates a recall or, in the case of an FDA requested recall or FDA mandated recall, the firm that has primary responsibility for the manufacture and (or) marketing of the product to be recalled',
    address_1 LowCardinality(String) COMMENT 'Street address (Line 1) of the Recalling Firm, if available',
    city LowCardinality(String) COMMENT 'City of the Recalling Firm, if available',
    country LowCardinality(String) COMMENT 'Country of the Recalling Firm, if available',
    additional_info_contact String COMMENT 'Contact information of the party that can be used to request additional information about the recall',
    reason_for_recall String COMMENT 'Information describing how the product is defective and violates the FD&C Act or related statutes',
    root_cause_description LowCardinality(String) COMMENT 'FDA determined general type of recall cause',
    action String COMMENT 'Action taken as part of the recall',
    product_quantity String COMMENT 'The amount of defective product subject to recall',
    distribution_pattern String COMMENT 'General area of initial distribution such as, “Distributors in 6 states: NY, VA, TX, GA, FL and MA; the Virgin Islands; Canada and Japan”. The term “nationwide” is defined to mean the fifty states or a significant...',
    openfda Tuple(
        device_name LowCardinality(String),
        medical_specialty_description LowCardinality(String),
        regulation_number LowCardinality(String),
        device_class LowCardinality(String)),
    state LowCardinality(String) COMMENT 'US state of the Recalling Firm, if available',
    postal_code LowCardinality(String) COMMENT 'ZIP or postal code of the Recalling Firm, if available',
    event_date_terminated Nullable(Date32) COMMENT 'Date that FDA determined recall actions were completed and terminated the recall',
    address_2 LowCardinality(String) COMMENT 'Street address (Line 2) of the Recalling Firm, if available',
    pma_numbers Array(String),
    event_date_created Nullable(Date32) COMMENT 'Date on which the recall record was created in the FDA database'
)
ENGINE = MergeTree
ORDER BY (product_code, product_res_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
