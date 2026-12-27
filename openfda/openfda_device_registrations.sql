-- openFDA device/registrationlisting: device establishments and the devices each of them lists.
ATTACH TABLE datasets.openfda_device_registrations UUID '9b655fde-1046-5376-b86c-b1cebfded8e5'
(
    k_number String COMMENT 'FDA-assigned premarket notification number, including leading letters',
    pma_number LowCardinality(String) COMMENT 'FDA-assigned premarket application number, including leading letters',
    proprietary_name Array(String),
    establishment_type Array(LowCardinality(String)),
    registration Tuple(
        registration_number String,
        fei_number String,
        status_code LowCardinality(String),
        initial_importer_flag LowCardinality(String),
        reg_expiry_date_year Nullable(UInt32),
        name String,
        address_line_1 String,
        address_line_2 LowCardinality(String),
        city String,
        state_code LowCardinality(String),
        iso_country_code LowCardinality(String),
        zip_code LowCardinality(String),
        postal_code String,
        us_agent Tuple(
            name LowCardinality(String),
            business_name LowCardinality(String),
            bus_phone_area_code LowCardinality(String),
            bus_phone_num LowCardinality(String),
            bus_phone_extn LowCardinality(String),
            fax_area_code LowCardinality(String),
            fax_num LowCardinality(String),
            email_address LowCardinality(String),
            address_line_1 LowCardinality(String),
            address_line_2 LowCardinality(String),
            city LowCardinality(String),
            state_code LowCardinality(String),
            iso_country_code LowCardinality(String),
            zip_code LowCardinality(String),
            postal_code LowCardinality(String)),
        owner_operator Tuple(
            firm_name String,
            owner_operator_number String,
            official_correspondent Tuple(
                first_name LowCardinality(String),
                middle_initial LowCardinality(String),
                last_name String,
                subaccount_company_name LowCardinality(String),
                phone_number String),
            contact_address Tuple(
                address_1 String,
                address_2 LowCardinality(String),
                city LowCardinality(String),
                state_code LowCardinality(String),
                state_province LowCardinality(String),
                iso_country_code LowCardinality(String),
                postal_code String))),
    products Array(Tuple(
        product_code LowCardinality(String),
        created_date Nullable(Date32),
        owner_operator_number String,
        exempt LowCardinality(String),
        openfda Tuple(
            device_name LowCardinality(String),
            medical_specialty_description LowCardinality(String),
            regulation_number LowCardinality(String),
            device_class LowCardinality(String),
            k_number Array(String),
            pma_number Array(String))))
)
ENGINE = MergeTree
ORDER BY (k_number, pma_number)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
