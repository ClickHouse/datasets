-- openFDA device/udi: the Global Unique Device Identification Database, one row per device version or model.
ATTACH TABLE datasets.openfda_device_udi UUID 'b9d17b8b-d0c4-52ff-b120-317cca26310c'
(
    company_name LowCardinality(String) COMMENT 'Company name associated with the labeler DUNS Number entered in the DI Record',
    brand_name String COMMENT 'The Proprietary/Trade/Brand name of the medical device as used in device labeling or in the catalog',
    public_device_record_key String,
    has_donation_id_number Nullable(Bool) COMMENT 'The Donation Identification Number is applicable to devices that are also regulated as HCT/Ps and is a number that is assigned to each donation.This number/code is required to be part of the UDI when included on the...',
    mri_safety LowCardinality(String) COMMENT 'Indicates the MRI Safety Information, if any, that is present in the device labeling',
    record_status LowCardinality(String) COMMENT 'Indicates the status of the DI Record',
    is_labeled_as_nrl Nullable(Bool) COMMENT 'Indicates that the device or packaging contains natural rubber that contacts humans as described under 21 CFR 801.437. The value `true` indicates that the device label or packaging contains one of the following...',
    is_rx Nullable(Bool) COMMENT 'Indicates whether the device requires a prescription',
    commercial_distribution_status LowCardinality(String) COMMENT 'Indicates whether the device is in commercial distribution as defined under 21 CFR 807.3(b)',
    device_description String COMMENT 'Additional relevant information about the device that is not already captured as a distinct GUDID data attribute',
    has_serial_number Nullable(Bool) COMMENT 'The number that allows for the identification of a device, indicating its position within a series',
    public_version_date Nullable(Date32) COMMENT 'Auto assigned the day file is generated with Time Stamp; All existing records will have first date assigned the day download file is generated with this data element',
    sterilization Tuple(
        is_sterile Nullable(Bool),
        is_sterilization_prior_use Nullable(Bool),
        sterilization_methods String),
    is_direct_marking_exempt Nullable(Bool) COMMENT 'The device is exempt from Direct Marking requirements under 21 CFR 801.45',
    public_version_number Nullable(UInt32) COMMENT 'Auto assigned version number, assigned just before file generation; All existing records will have version 1 assigned',
    labeler_duns_number LowCardinality(String) COMMENT 'The DUNS Number is a unique nine-digit identifier for businesses',
    is_labeled_as_no_nrl Nullable(Bool) COMMENT 'Indicates that natural rubber latex was not used as materials in the manufacture of the medical product and container and the device labeling contains this information',
    identifiers Array(Tuple(
        id String,
        `type` LowCardinality(String),
        issuing_agency LowCardinality(String),
        unit_of_use_id String,
        quantity_per_package Nullable(UInt32),
        package_status LowCardinality(String),
        package_type LowCardinality(String),
        package_discontinue_date Nullable(Date32))),
    is_single_use Nullable(Bool) COMMENT 'Indicates that the device is intended for one use or on a single patient during a single procedure',
    is_otc Nullable(Bool) COMMENT 'Indicates that the device does not require a prescription to use and can be purchased over the counter',
    version_or_model_number String COMMENT 'The version or model found on the device label or accompanying packaging used to identify a category or design of a device',
    has_manufacturing_date Nullable(Bool) COMMENT 'The date on which a device is manufactured.This date is required to be part of the UDI when included on the label in order to provide the means to track the device back to its manufacturing source or otherwise allow...',
    is_combination_product Nullable(Bool) COMMENT 'Indicates that the product is comprised of two or more regulated products that are physically, chemically, or otherwise combined or mixed and produced as a single entity; packaged together as a single package; or...',
    is_kit Nullable(Bool) COMMENT 'Indicates that the device is a convenience, combination, in vitro diagnostic (IVD), or medical procedure kit',
    product_codes Array(Tuple(
        code LowCardinality(String),
        name LowCardinality(String),
        openfda Tuple(
            device_name LowCardinality(String),
            medical_specialty_description LowCardinality(String),
            regulation_number LowCardinality(String),
            device_class LowCardinality(String)))),
    device_count_in_base_package Nullable(UInt32) COMMENT 'Number of medical devices in the base package',
    is_pm_exempt Nullable(Bool) COMMENT 'Indicates whether the device is exempt from premarket notification requirements',
    has_lot_or_batch_number Nullable(Bool) COMMENT 'The number assigned to one or more device(s) that consist of a single type, model, class, size, composition, or software version that are manufactured under essentially the same conditions and that are intended to...',
    catalog_number String COMMENT 'The catalog, reference, or product number found on the device label or accompanying packaging to identify a particular product',
    public_version_status LowCardinality(String),
    has_expiration_date Nullable(Bool) COMMENT 'The date by which the label of a device states the device must or should be used',
    is_hct_p Nullable(Bool) COMMENT 'Indicates that the product contains or consists of human cells or tissues that are intended for implantation, transplantation, infusion, or transfer into a human recipient as defined under 21 CFR 1271.3',
    gmdn_terms Array(Tuple(
        code LowCardinality(String),
        name LowCardinality(String),
        definition LowCardinality(String),
        implantable Nullable(Bool),
        code_status LowCardinality(String))) COMMENT 'GMDN content, copyright of The GMDN Agency: commercial use and AI training need its license. See LICENSE-openfda.txt',
    publish_date Nullable(Date32) COMMENT 'Indicates the date the DI Record gets published and is available via Public Search',
    storage Array(Tuple(
        `type` LowCardinality(String),
        high Tuple(
            unit LowCardinality(String),
            value LowCardinality(String)),
        low Tuple(
            unit LowCardinality(String),
            value LowCardinality(String)),
        special_conditions LowCardinality(String))),
    customer_contacts Array(Tuple(
        phone LowCardinality(String),
        email LowCardinality(String),
        ext LowCardinality(String))),
    commercial_distribution_end_date Nullable(Date32) COMMENT 'Indicates the date the device is no longer held or offered for sale',
    premarket_submissions Array(Tuple(
        submission_number String,
        supplement_number LowCardinality(String))),
    device_sizes Array(Tuple(
        `type` LowCardinality(String),
        value LowCardinality(String),
        unit LowCardinality(String),
        text String))
)
ENGINE = MergeTree
ORDER BY (company_name, brand_name, public_device_record_key)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
